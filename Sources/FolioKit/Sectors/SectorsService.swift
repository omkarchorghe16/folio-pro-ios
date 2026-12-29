import Foundation

/// What the Sectors screen needs from the backends. A fake implements it in tests and previews.
public protocol SectorsServicing: Sendable {
    func listSectors(market: ResearchMarket) async throws -> [ResearchSector]
    /// The industries of a sector, A to Z.
    func industries(market: ResearchMarket, sectorID: Int) async throws -> [ResearchIndustry]
    func favoriteSectorIDs(market: ResearchMarket) async throws -> Set<Int>
    /// The user's saved order of the sector list (ids; sectors it does not name follow).
    func sectorOrder(market: ResearchMarket) async throws -> [Int]
    func setFavorite(market: ResearchMarket, sectorID: Int, isFavorite: Bool) async throws
    /// Saves the order of the whole list (ids, top first).
    func saveSectorOrder(market: ResearchMarket, ids: [Int]) async throws
}

/// Sector lists from folio-market-feed-svc (`/api/research/sectors`) and the user's favorites and order from
/// folio-portfolio-api (`/api/v1/users/{id}/favorite-sectors|sector-order/{us|india}`), both behind one address.
public struct SectorsService: SectorsServicing {
    private let client: APIClient
    private let userID: Int

    /// There is no login yet: every call acts as user 1, as in the web app.
    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    public func listSectors(market: ResearchMarket) async throws -> [ResearchSector] {
        try await client.get([ResearchSector].self, path: "/api/research/sectors", query: ["market": market.rawValue])
    }

    public func industries(market: ResearchMarket, sectorID: Int) async throws -> [ResearchIndustry] {
        try await client.get([ResearchIndustry].self, path: "/api/research/sectors/\(sectorID)/industries", query: ["market": market.rawValue])
    }

    public func favoriteSectorIDs(market: ResearchMarket) async throws -> Set<Int> {
        let answer = try await client.get(SectorIDs.self, path: userPath("favorite-sectors", market))
        return Set(answer.sectorIds)
    }

    public func sectorOrder(market: ResearchMarket) async throws -> [Int] {
        try await client.get(SectorIDs.self, path: userPath("sector-order", market)).sectorIds
    }

    public func setFavorite(market: ResearchMarket, sectorID: Int, isFavorite: Bool) async throws {
        try await client.put(path: "\(userPath("favorite-sectors", market))/\(sectorID)", body: FavoriteBody(isFavorite: isFavorite))
    }

    public func saveSectorOrder(market: ResearchMarket, ids: [Int]) async throws {
        try await client.put(path: userPath("sector-order", market), body: SectorIDs(sectorIds: ids))
    }

    private func userPath(_ resource: String, _ market: ResearchMarket) -> String {
        "/api/v1/users/\(userID)/\(resource)/\(market.pathSegment)"
    }

    private struct SectorIDs: Codable, Sendable { let sectorIds: [Int] }
    private struct FavoriteBody: Encodable, Sendable { let isFavorite: Bool }
}

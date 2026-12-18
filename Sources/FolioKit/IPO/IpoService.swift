import Foundation

public protocol IpoServicing: Sendable {
    /// US: one call gives every status, so `status` is not used. India: one status.
    func listings(market: WatchlistMarket, status: String) async throws -> [IpoListing]
    /// Nil when the provider has nothing more.
    func detail(market: WatchlistMarket, ipo: IpoListing) async throws -> IpoDetail?
    func favorites(market: WatchlistMarket) async throws -> [String]
    func order(market: WatchlistMarket) async throws -> [String]
    func setFavorite(market: WatchlistMarket, id: String, isFavorite: Bool) async throws
    /// Saves the order of the IPO ids, top first; it applies in every status.
    func saveOrder(market: WatchlistMarket, ids: [String]) async throws
}

/// IPOs from folio-market-feed-svc; favorites and the saved order from folio-portfolio-api.
public struct IpoService: IpoServicing {
    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    private func segment(_ market: WatchlistMarket) -> String { market == .us ? "us" : "india" }

    public func listings(market: WatchlistMarket, status: String) async throws -> [IpoListing] {
        try await client.get([IpoListing].self, path: "/api/ipo/\(segment(market))",
                             query: market == .us ? [:] : ["status": status])
    }

    public func detail(market: WatchlistMarket, ipo: IpoListing) async throws -> IpoDetail? {
        if market == .us {
            guard let symbol = ipo.symbol, !symbol.isEmpty else { return nil }
            let data = try await client.getData(path: "/api/ipo/us/\(symbol)")
            return data.isEmpty ? nil : try JSONDecoder().decode(IpoDetail.self, from: data)
        }
        return try await client.get(IpoDetail.self, path: "/api/ipo/india/\(ipo.id)", query: [:])
    }

    public func favorites(market: WatchlistMarket) async throws -> [String] {
        try await client.get(Ids.self, path: "/api/v1/users/\(userID)/favorite-ipos/\(segment(market))", query: [:]).ipoIds
    }

    public func order(market: WatchlistMarket) async throws -> [String] {
        try await client.get(Ids.self, path: "/api/v1/users/\(userID)/ipo-order/\(segment(market))", query: [:]).ipoIds
    }

    public func setFavorite(market: WatchlistMarket, id: String, isFavorite: Bool) async throws {
        try await client.put(path: "/api/v1/users/\(userID)/favorite-ipos/\(segment(market))/\(id)",
                             body: Favorite(isFavorite: isFavorite))
    }

    public func saveOrder(market: WatchlistMarket, ids: [String]) async throws {
        try await client.put(path: "/api/v1/users/\(userID)/ipo-order/\(segment(market))", body: Ids(ipoIds: ids))
    }

    private struct Ids: Codable, Sendable { let ipoIds: [String] }
    private struct Favorite: Encodable, Sendable { let isFavorite: Bool }
}

public struct DemoIpoService: IpoServicing {
    public init() {}

    public func listings(market: WatchlistMarket, status: String) async throws -> [IpoListing] {
        market == .us
            ? [IpoListing(id: "DEMO", symbol: "DEMO", name: "Demo Robotics", status: "expected", priceLow: 14, priceHigh: 16,
                          offerSize: 115_000_000)]
            : status == "open" ? [IpoListing(id: "demo-foods", name: "Demo Foods", status: "open", issueType: "sme",
                                             priceLow: 71, priceHigh: 75, offerSize: 180_000_000)] : []
    }

    public func detail(market: WatchlistMarket, ipo: IpoListing) async throws -> IpoDetail? {
        var detail = IpoDetail()
        detail.lotSize = 100
        return detail
    }

    public func favorites(market: WatchlistMarket) async throws -> [String] { [] }
    public func order(market: WatchlistMarket) async throws -> [String] { [] }
    public func setFavorite(market: WatchlistMarket, id: String, isFavorite: Bool) async throws {}
    public func saveOrder(market: WatchlistMarket, ids: [String]) async throws {}
}

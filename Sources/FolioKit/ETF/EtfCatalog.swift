import Foundation

public struct Etf: Decodable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let symbol: String
    public let name: String?
    public var favorite: Bool

    public init(id: Int, symbol: String, name: String? = nil, favorite: Bool = false) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.favorite = favorite
    }
}

/// A type (S&P 500, Gold…) or a sector group; the app shows the types, as the web page does.
public struct EtfGroup: Decodable, Equatable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let kind: String
    public let name: String
    public var etfIds: [Int]
    public var favorite: Bool

    public init(id: Int, kind: String = "TYPE", name: String, etfIds: [Int], favorite: Bool = false) {
        self.id = id
        self.kind = kind
        self.name = name
        self.etfIds = etfIds
        self.favorite = favorite
    }
}

public struct EtfCatalog: Decodable, Equatable, Sendable {
    public var categories: [EtfGroup]
    public var etfs: [Etf]

    public init(categories: [EtfGroup] = [], etfs: [Etf] = []) {
        self.categories = categories
        self.etfs = etfs
    }
}

public protocol EtfCatalogServicing: Sendable {
    func catalog(market: WatchlistMarket) async throws -> EtfCatalog
    func setFavorite(market: WatchlistMarket, etfID: Int, isFavorite: Bool) async throws
    func setTypeFavorite(market: WatchlistMarket, typeID: Int, isFavorite: Bool) async throws
    /// Saves the order of all ETF types, top first. The catalog is shared, as in the web app.
    func saveTypeOrder(market: WatchlistMarket, ids: [Int]) async throws
    /// Saves the order of the ETFs of one type.
    func saveEtfOrder(market: WatchlistMarket, typeID: Int, ids: [Int]) async throws
}

/// The ETF types and favorites kept by folio-portfolio-api.
public struct EtfCatalogService: EtfCatalogServicing {
    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    public func catalog(market: WatchlistMarket) async throws -> EtfCatalog {
        try await client.get(EtfCatalog.self, path: base(market), query: ["userId": String(userID)])
    }

    public func setFavorite(market: WatchlistMarket, etfID: Int, isFavorite: Bool) async throws {
        try await client.put(path: "\(base(market))/favorites/\(etfID)", query: ["userId": String(userID)],
                             body: Favorite(isFavorite: isFavorite))
    }

    public func setTypeFavorite(market: WatchlistMarket, typeID: Int, isFavorite: Bool) async throws {
        try await client.put(path: "\(base(market))/category-favorites/\(typeID)", query: ["userId": String(userID)],
                             body: Favorite(isFavorite: isFavorite))
    }

    public func saveTypeOrder(market: WatchlistMarket, ids: [Int]) async throws {
        try await client.put(path: "\(base(market))/category-order", body: TypeOrder(kind: "TYPE", categoryIds: ids))
    }

    public func saveEtfOrder(market: WatchlistMarket, typeID: Int, ids: [Int]) async throws {
        try await client.put(path: "\(base(market))/categories/\(typeID)/etf-order", body: EtfOrder(etfIds: ids))
    }

    private func base(_ market: WatchlistMarket) -> String { "/api/v1/etf-catalog/\(market == .us ? "us" : "india")" }
    private struct Favorite: Encodable, Sendable { let isFavorite: Bool }
    private struct TypeOrder: Encodable, Sendable { let kind: String; let categoryIds: [Int] }
    private struct EtfOrder: Encodable, Sendable { let etfIds: [Int] }
}

public struct DemoEtfCatalogService: EtfCatalogServicing {
    public init() {}

    public func catalog(market: WatchlistMarket) async throws -> EtfCatalog {
        EtfCatalog(categories: [EtfGroup(id: 1, name: "Broad market", etfIds: [1, 2], favorite: true),
                                EtfGroup(id: 2, name: "Gold", etfIds: [3])],
                   etfs: [Etf(id: 1, symbol: "DDD"), Etf(id: 2, symbol: "EEE"), Etf(id: 3, symbol: "GGG", name: "Gamma Gold", favorite: true)])
    }

    public func setFavorite(market: WatchlistMarket, etfID: Int, isFavorite: Bool) async throws {}
    public func setTypeFavorite(market: WatchlistMarket, typeID: Int, isFavorite: Bool) async throws {}
    public func saveTypeOrder(market: WatchlistMarket, ids: [Int]) async throws {}
    public func saveEtfOrder(market: WatchlistMarket, typeID: Int, ids: [Int]) async throws {}
}

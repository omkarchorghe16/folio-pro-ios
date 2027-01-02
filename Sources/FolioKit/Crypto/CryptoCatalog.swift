import Foundation
import Observation

public struct CryptoCoin: Decodable, Equatable, Identifiable, Sendable {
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

    public var title: String { name.flatMap { $0.isEmpty ? nil : $0 } ?? symbol }
}

public struct CryptoGroup: Decodable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let name: String
    public var coinIds: [Int]
    public var favorite: Bool

    public init(id: Int, name: String, coinIds: [Int], favorite: Bool = false) {
        self.id = id
        self.name = name
        self.coinIds = coinIds
        self.favorite = favorite
    }
}

public struct CryptoCatalog: Decodable, Equatable, Sendable {
    public var categories: [CryptoGroup]
    public var coins: [CryptoCoin]

    public init(categories: [CryptoGroup] = [], coins: [CryptoCoin] = []) {
        self.categories = categories
        self.coins = coins
    }
}

public protocol CryptoCatalogServicing: Sendable {
    func catalog() async throws -> CryptoCatalog
    func setCoinFavorite(id: Int, isFavorite: Bool) async throws
    func setGroupFavorite(id: Int, isFavorite: Bool) async throws
    /// Saves the order of the groups, top first.
    func saveGroupOrder(ids: [Int]) async throws
    /// Saves the order of the coins of one group.
    func saveCoinOrder(groupID: Int, ids: [Int]) async throws
    func addGroup(name: String, description: String?) async throws
    /// Adds a coin to one or more groups.
    func addCoin(symbol: String, name: String?, groupIDs: [Int]) async throws
}

/// The user's groups of coins and favorites, kept by folio-portfolio-api.
public struct CryptoCatalogService: CryptoCatalogServicing {
    private let client: APIClient
    private let userID: Int
    private let base = "/api/v1/crypto-catalog"

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    private var user: [String: String] { ["userId": String(userID)] }

    public func catalog() async throws -> CryptoCatalog {
        try await client.get(CryptoCatalog.self, path: base, query: user)
    }

    public func setCoinFavorite(id: Int, isFavorite: Bool) async throws {
        try await client.put(path: "\(base)/coin-favorites/\(id)", query: user, body: Favorite(isFavorite: isFavorite))
    }

    public func setGroupFavorite(id: Int, isFavorite: Bool) async throws {
        try await client.put(path: "\(base)/category-favorites/\(id)", query: user, body: Favorite(isFavorite: isFavorite))
    }

    public func saveGroupOrder(ids: [Int]) async throws {
        try await client.put(path: "\(base)/category-order", query: user, body: GroupOrder(categoryIds: ids))
    }

    public func saveCoinOrder(groupID: Int, ids: [Int]) async throws {
        try await client.put(path: "\(base)/categories/\(groupID)/coin-order", query: user, body: CoinOrder(coinIds: ids))
    }

    public func addGroup(name: String, description: String?) async throws {
        _ = try await client.post(JSONValue.self, path: "\(base)/categories", query: user, body: NewGroup(name: name, description: description))
    }

    public func addCoin(symbol: String, name: String?, groupIDs: [Int]) async throws {
        _ = try await client.post(JSONValue.self, path: "\(base)/coins", query: user,
                                  body: NewCoin(symbol: symbol, name: name, categoryIds: groupIDs))
    }

    private struct NewGroup: Encodable, Sendable { let name: String; let description: String? }
    private struct NewCoin: Encodable, Sendable { let symbol: String; let name: String?; let categoryIds: [Int] }
    private struct Favorite: Encodable, Sendable { let isFavorite: Bool }
    private struct GroupOrder: Encodable, Sendable { let categoryIds: [Int] }
    private struct CoinOrder: Encodable, Sendable { let coinIds: [Int] }
}

public struct DemoCryptoCatalogService: CryptoCatalogServicing {
    public init() {}

    public func catalog() async throws -> CryptoCatalog {
        CryptoCatalog(categories: [CryptoGroup(id: 1, name: "Layer 1", coinIds: [1, 2], favorite: true),
                                   CryptoGroup(id: 2, name: "DeFi", coinIds: [3])],
                      coins: [CryptoCoin(id: 1, symbol: "AAA", name: "Alpha Coin"), CryptoCoin(id: 2, symbol: "BBB", name: "Beta Coin"),
                              CryptoCoin(id: 3, symbol: "GGG", name: "Gamma Token", favorite: true)])
    }

    public func setCoinFavorite(id: Int, isFavorite: Bool) async throws {}
    public func setGroupFavorite(id: Int, isFavorite: Bool) async throws {}
    public func saveGroupOrder(ids: [Int]) async throws {}
    public func saveCoinOrder(groupID: Int, ids: [Int]) async throws {}
    public func addGroup(name: String, description: String?) async throws {}
    public func addCoin(symbol: String, name: String?, groupIDs: [Int]) async throws {}
}

/// The Crypto screen: groups with their coins, a filter and favorites.
@MainActor @Observable
public final class CryptoViewModel {
    public enum State: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var catalog = CryptoCatalog()
    public private(set) var message: String?
    public var query = ""

    private var saving: Set<String> = []
    public let service: any CryptoCatalogServicing

    public init(service: any CryptoCatalogServicing) {
        self.service = service
    }

    /// Groups whose name, or one of whose coins, contains the filter text.
    public var shownGroups: [CryptoGroup] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return catalog.categories }
        return catalog.categories.filter { group in
            group.name.lowercased().contains(text) || coins(in: group).contains {
                $0.symbol.lowercased().contains(text) || $0.title.lowercased().contains(text)
            }
        }
    }

    public var favoriteGroups: [CryptoGroup] { shownGroups.filter(\.favorite) }
    public var otherGroups: [CryptoGroup] { shownGroups.filter { !$0.favorite } }

    /// The starred coins by ticker; the filter also looks at their names.
    public var favoriteCoins: [CryptoCoin] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        return catalog.coins
            .filter { $0.favorite && (text.isEmpty || $0.symbol.lowercased().contains(text) || $0.title.lowercased().contains(text)) }
            .sorted { $0.symbol < $1.symbol }
    }

    public func group(_ id: Int) -> CryptoGroup? { catalog.categories.first { $0.id == id } }

    public func coins(in group: CryptoGroup) -> [CryptoCoin] {
        let byID = Dictionary(catalog.coins.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return group.coinIds.compactMap { byID[$0] }
    }

    public func load() async {
        if catalog.categories.isEmpty { state = .loading }
        do {
            catalog = try await service.catalog()
            state = .loaded
        } catch is CancellationError {
            state = catalog.categories.isEmpty ? .idle : .loaded
        } catch {
            state = .failed(Self.message(error))
        }
    }

    /// Groups can be moved while the list is not filtered.
    public var canReorderGroups: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Moves groups within the favorites or within the others. The new order shows at once and is put back, with a
    /// message, if saving fails.
    public func moveGroups(favorites inFavorites: Bool, from source: IndexSet, to destination: Int) async {
        guard canReorderGroups else { return }
        let section = (inFavorites ? favoriteGroups : otherGroups).map(\.id)
        let moved = ListOrder.moved(section, from: source, to: destination)
        guard moved != section else { return }
        let ids = inFavorites ? moved + otherGroups.map(\.id) : favoriteGroups.map(\.id) + moved
        let before = catalog
        message = nil
        let byID = Dictionary(catalog.categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        catalog.categories = ids.compactMap { byID[$0] }
        do {
            try await service.saveGroupOrder(ids: ids)
        } catch {
            catalog = before
            message = "The order was not saved. " + Self.message(error)
        }
    }

    /// Moves coins within a group.
    public func moveCoins(in group: CryptoGroup, from source: IndexSet, to destination: Int) async {
        let ids = ListOrder.moved(group.coinIds, from: source, to: destination)
        guard ids != group.coinIds else { return }
        let before = catalog
        message = nil
        for index in catalog.categories.indices where catalog.categories[index].id == group.id {
            catalog.categories[index].coinIds = ids
        }
        do {
            try await service.saveCoinOrder(groupID: group.id, ids: ids)
        } catch {
            catalog = before
            message = "The order was not saved. " + Self.message(error)
        }
    }

    public func toggleFavorite(group: CryptoGroup) async {
        let wanted = !group.favorite
        await save(key: "group \(group.id)", wanted: wanted, apply: { favorite in
            for index in self.catalog.categories.indices where self.catalog.categories[index].id == group.id {
                self.catalog.categories[index].favorite = favorite
            }
        }) { try await self.service.setGroupFavorite(id: group.id, isFavorite: wanted) }
    }

    public func toggleFavorite(coin: CryptoCoin) async {
        let wanted = !coin.favorite
        await save(key: "coin \(coin.id)", wanted: wanted, apply: { favorite in
            for index in self.catalog.coins.indices where self.catalog.coins[index].id == coin.id {
                self.catalog.coins[index].favorite = favorite
            }
        }) { try await self.service.setCoinFavorite(id: coin.id, isFavorite: wanted) }
    }

    /// The star shows at once and is put back if saving fails.
    private func save(key: String, wanted: Bool, apply: (Bool) -> Void, request: () async throws -> Void) async {
        guard saving.insert(key).inserted else { return }
        defer { saving.remove(key) }
        message = nil
        apply(wanted)
        do {
            try await request()
        } catch {
            apply(!wanted)
            message = "The favorite was not saved. " + Self.message(error)
        }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

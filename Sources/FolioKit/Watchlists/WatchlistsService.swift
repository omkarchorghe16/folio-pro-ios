import Foundation

public protocol WatchlistsServicing: Sendable {
    func watchlists(market: WatchlistMarket) async throws -> [Watchlist]
    /// Answers the saved rows. The backend refuses a symbol the list already has.
    func add(symbol: String, name: String, to list: Watchlist) async throws -> [WatchlistItem]
    func remove(symbol: String, from list: Watchlist) async throws
    /// Stars the stock in all of the user's watchlists of the market.
    func setStockFavorite(market: WatchlistMarket, symbol: String, isFavorite: Bool) async throws
    func setListFavorite(id: Int, isFavorite: Bool) async throws
    func exportCSV(market: WatchlistMarket) async throws -> Data
    func importCSV(market: WatchlistMarket, fileName: String, contents: Data) async throws -> WatchlistImportSummary
}

/// Watchlists from folio-portfolio-api (`/api/v1/watchlists`).
public struct WatchlistsService: WatchlistsServicing {
    private let client: APIClient
    private let userID: Int
    private let base = "/api/v1/watchlists"

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    private var user: [String: String] { ["userId": String(userID)] }

    public func watchlists(market: WatchlistMarket) async throws -> [Watchlist] {
        try await client.get([Watchlist].self, path: base, query: ["market": market.rawValue])
    }

    public func add(symbol: String, name: String, to list: Watchlist) async throws -> [WatchlistItem] {
        try await client.post([WatchlistItem].self, path: itemsPath(list), query: user,
                              body: NewItems(items: [NewItem(symbol: symbol, name: String(name.prefix(160)))]))
    }

    public func remove(symbol: String, from list: Watchlist) async throws {
        try await client.delete(path: "\(itemsPath(list))/\(symbol)", query: user)
    }

    public func setStockFavorite(market: WatchlistMarket, symbol: String, isFavorite: Bool) async throws {
        try await client.put(path: "\(base)/\(segment(market))/favorite-symbols/\(symbol)", query: user,
                             body: Favorite(isFavorite: isFavorite))
    }

    public func setListFavorite(id: Int, isFavorite: Bool) async throws {
        try await client.patch(path: "\(base)/\(id)/favorite", query: user, body: Favorite(isFavorite: isFavorite))
    }

    public func exportCSV(market: WatchlistMarket) async throws -> Data {
        try await client.getData(path: "\(base)/export", query: user.merging(["market": market.portfolioPath]) { first, _ in first })
    }

    public func importCSV(market: WatchlistMarket, fileName: String, contents: Data) async throws -> WatchlistImportSummary {
        try await client.upload(WatchlistImportSummary.self, path: "\(base)/import",
                                query: user.merging(["market": market == .us ? "USA" : "India"]) { first, _ in first },
                                fileName: fileName, contents: contents)
    }

    private func segment(_ market: WatchlistMarket) -> String { market == .us ? "us" : "india" }
    private func itemsPath(_ list: Watchlist) -> String { "\(base)/\(segment(list.market))/\(list.id)/items" }

    private struct NewItem: Encodable, Sendable { let symbol: String; let name: String }
    private struct NewItems: Encodable, Sendable { let items: [NewItem] }
    private struct Favorite: Encodable, Sendable { let isFavorite: Bool }
}

public struct DemoWatchlistsService: WatchlistsServicing {
    public init() {}

    public func watchlists(market: WatchlistMarket) async throws -> [Watchlist] {
        let items = [
            WatchlistItem(id: 1, symbol: "MSFT", name: "Microsoft", isFavorite: true),
            WatchlistItem(id: 2, symbol: "AAPL", name: "Apple"),
        ]
        return [
            Watchlist(id: 2, name: "Core", market: market, currency: market == .us ? "USD" : "INR", items: items),
            Watchlist(id: 1, name: "Favorites", market: market, currency: market == .us ? "USD" : "INR", isFavorite: true, items: [items[0]]),
        ]
    }

    // Demo data is fixed: changes succeed and are kept only on screen.
    public func add(symbol: String, name: String, to list: Watchlist) async throws -> [WatchlistItem] {
        [WatchlistItem(id: 100 + list.items.count, symbol: symbol, name: name)]
    }

    public func remove(symbol: String, from list: Watchlist) async throws {}
    public func setStockFavorite(market: WatchlistMarket, symbol: String, isFavorite: Bool) async throws {}
    public func setListFavorite(id: Int, isFavorite: Bool) async throws {}
    public func exportCSV(market: WatchlistMarket) async throws -> Data { Data("Core\nMSFT\n".utf8) }

    public func importCSV(market: WatchlistMarket, fileName: String, contents: Data) async throws -> WatchlistImportSummary {
        WatchlistImportSummary(watchlistsCreated: 0, watchlistsUpdated: 0, itemsCreated: 0, itemsSkipped: 0,
                               itemsInvalid: 0, watchlistNames: [])
    }
}

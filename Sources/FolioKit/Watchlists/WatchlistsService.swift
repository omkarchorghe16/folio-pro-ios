import Foundation

public protocol WatchlistsServicing: Sendable {
    func watchlists(market: WatchlistMarket) async throws -> [Watchlist]
}

/// Watchlists from folio-portfolio-api (`GET /api/v1/watchlists?market=US|INDIA`). Read only for now.
public struct WatchlistsService: WatchlistsServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func watchlists(market: WatchlistMarket) async throws -> [Watchlist] {
        try await client.get([Watchlist].self, path: "/api/v1/watchlists", query: ["market": market.rawValue])
    }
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
}

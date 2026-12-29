import Foundation
import Observation

/// The stars of stocks outside the watchlists: in Search, the screener and on a stock's page. A star belongs to a stock that is in at
/// least one watchlist of its market, as on the web; any other stock is saved to a list first.
@MainActor @Observable
public final class StockFavorites {
    public enum Outcome: Equatable, Sendable {
        case saved
        /// The stock is in no watchlist yet: ask which one it goes to, then star it.
        case needsWatchlist
        case failed(String)
    }

    /// The stocks of all lists by market: symbol to star.
    private var stars: [WatchlistMarket: [String: Bool]] = [:]
    private var saving: Set<String> = []
    private var generation = 0

    public init() {}

    public func isFavorite(_ stock: StockRef) -> Bool { stars[stock.market]?[key(stock)] ?? false }

    /// Reads the stars of a market; when that fails the last known ones stay.
    public func load(_ market: WatchlistMarket, from service: any WatchlistsServicing) async {
        let mine = generation
        guard let lists = try? await service.watchlists(market: market), mine == generation else { return }
        var found: [String: Bool] = [:]
        for item in lists.flatMap(\.items) {
            let symbol = WatchlistSymbol.normalized(item.symbol, market: market)
            found[symbol] = item.isFavorite || found[symbol] == true
        }
        // A star that is being saved now is newer than this answer.
        for stock in saving where found[stock] != nil { found[stock] = stars[market]?[stock] }
        stars[market] = found
    }

    /// The star shows at once and is put back if saving fails.
    public func toggle(_ stock: StockRef, with service: any WatchlistsServicing) async -> Outcome {
        let symbol = key(stock)
        if stars[stock.market] == nil { await load(stock.market, from: service) }
        guard let known = stars[stock.market] else { return .failed("Your watchlists could not be loaded.") }
        guard let isOn = known[symbol] else { return .needsWatchlist }
        guard saving.insert(symbol).inserted else { return .saved }
        defer { saving.remove(symbol) }
        stars[stock.market]?[symbol] = !isOn
        do {
            try await service.setStockFavorite(market: stock.market, symbol: symbol, isFavorite: !isOn)
            return .saved
        } catch {
            stars[stock.market]?[symbol] = isOn
            return .failed("The favorite was not saved. " + ((error as? APIError)?.userMessage ?? error.localizedDescription))
        }
    }

    /// Forgets everything: another person signed in, or another server.
    public func reset() {
        generation += 1
        stars = [:]
    }

    private func key(_ stock: StockRef) -> String { WatchlistSymbol.normalized(stock.symbol, market: stock.market) }
}

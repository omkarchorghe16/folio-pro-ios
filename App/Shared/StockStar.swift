import FolioKit
import SwiftUI

/// The favorite star of a stock anywhere outside the watchlists. A stock that is in no watchlist yet is first saved to one: the star
/// then asks the screen for the watchlist popup (`saveToWatchlistPopup`).
struct StockStar: View {
    let stock: StockRef
    let ask: (SaveRequest) -> Void
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        StarButton(isOn: environment.favorites.isFavorite(stock), name: stock.symbol) {
            guard let service = environment.makeWatchlistsService() else { return }
            Task {
                switch await environment.favorites.toggle(stock, with: service) {
                case .saved: break
                case .needsWatchlist: ask(SaveRequest(stock: stock, stars: true))
                case let .failed(problem): ask(SaveRequest(stock: stock, problem: problem))
                }
            }
        }
    }
}

extension View {
    /// Reads the stars of these markets when the screen shows.
    func loadsStockStars(_ markets: [WatchlistMarket]) -> some View { modifier(StockStarsLoader(markets: markets)) }
}

private struct StockStarsLoader: ViewModifier {
    let markets: [WatchlistMarket]
    @Environment(AppEnvironmentModel.self) private var environment

    func body(content: Content) -> some View {
        content.task(id: markets) {
            guard let service = environment.makeWatchlistsService() else { return }
            for market in markets { await environment.favorites.load(market, from: service) }
        }
    }
}

import FolioKit
import SwiftUI

/// One stock on one low row: symbol and name, where the price sits in its 52-week range (when that column is chosen), the price,
/// and a badge with the day's change. Everything else is on the stock's page.
struct WatchlistRow: View {
    let item: WatchlistItem
    let quote: Quote?
    let currency: String
    let isLoading: Bool
    let figure: RowFigure?
    /// The person chose the 52-week range column.
    var showsRange = false
    let open: () -> Void
    let nextFigure: () -> Void

    var body: some View {
        let name = quote?.companyName ?? item.name
        CompactStockRow(symbol: item.symbol, detail: name == item.symbol ? "" : name, isFavorite: item.isFavorite,
                        value: PriceFormat.price(quote?.price, currency: currency), isLoading: quote == nil && isLoading,
                        figure: figure, open: open, nextFigure: nextFigure) {
            if showsRange, let range = WeekRange(quote: quote) {
                MiniRangeBar(range: range, market: currency == "INR" ? .india : .us)
            }
        }
    }
}

/// The 52-week range without its figures: a line with a dot at the price. The table and the stock's page show the figures.
struct MiniRangeBar: View {
    let range: WeekRange
    let market: WatchlistMarket
    private let width: CGFloat = 40
    private let dot: CGFloat = 7

    var body: some View {
        Capsule().fill(Theme.buttonBorder)
            .frame(width: width, height: 3)
            .overlay(alignment: .leading) {
                Circle().fill(Theme.text).frame(width: dot, height: dot).offset(x: (width - dot) * range.fraction)
            }
            .accessibilityElement()
            .accessibilityLabel(range.summary(market: market))
    }
}

#Preview {
    List {
        ForEach(["AAPL", "MSFT"], id: \.self) { symbol in
            let quote = Quote(symbol: symbol, price: 338.65, change: -2.78, changePercent: -0.81)
            WatchlistRow(item: WatchlistItem(id: 1, symbol: symbol, name: "A company", isFavorite: true), quote: quote,
                         currency: "USD", isLoading: false, figure: RowFigure.day(quote).first) {} nextFigure: {}
                .compactRow()
        }
    }
    .listStyle(.plain).themedScroll().preferredColorScheme(.dark)
}

import FolioKit
import SwiftUI

/// One stock: symbol and name on the left, price and change on the right ("—" while missing).
struct WatchlistRow: View {
    let item: WatchlistItem
    let quote: Quote?
    let currency: String
    let isLoading: Bool
    /// The person's chosen columns beyond the price and change.
    var extras: [WatchlistExtra] = []

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(item.symbol).font(.headline)
                    if item.isFavorite {
                        Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.accent).accessibilityLabel("Favorite")
                    }
                }
                let name = quote?.companyName ?? item.name
                if name != item.symbol {
                    Text(name).font(.subheadline).foregroundStyle(Theme.muted).lineLimit(2)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if quote == nil && isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Text(PriceFormat.price(quote?.price, currency: currency)).font(.headline).monospacedDigit()
                    Text("\(PriceFormat.change(quote?.change)) (\(PriceFormat.percent(quote?.changePercent)))")
                        .font(.caption).monospacedDigit().foregroundStyle(color)
                    ForEach(extras, id: \.label) { extra in
                        if let range = extra.range {
                            WeekRangeBar(range: range, market: currency == "INR" ? .india : .us).padding(.top, 2)
                        } else {
                            Text("\(extra.label) \(extra.value)").font(.caption2).monospacedDigit().foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch quote?.direction {
        case .up: Theme.positive
        case .down: Theme.negative
        default: Theme.muted
        }
    }
}

#Preview {
    List {
        WatchlistRow(item: WatchlistItem(id: 1, symbol: "AAPL", name: "Apple", isFavorite: true),
                     quote: Quote(symbol: "AAPL", price: 338.65, change: -2.78, changePercent: -0.81), currency: "USD", isLoading: false)
        WatchlistRow(item: WatchlistItem(id: 2, symbol: "MSFT", name: "MSFT"), quote: nil, currency: "USD", isLoading: false)
    }
    .preferredColorScheme(.dark)
}

import FolioKit
import SwiftUI

/// Both markets on one screen: value, today and total gain, and what each is made of, then the holdings that moved most today.
struct PortfolioOverviewList: View {
    let overview: PortfolioOverviewModel
    let open: (WatchlistMarket) -> Void
    let openStock: (StockRef) -> Void
    @AppStorage("folio.moverFigure") private var figureLabel = "Day change %"
    @Environment(\.amountsHidden) private var amountsHidden

    var body: some View {
        if overview.markets.allSatisfy({ $0.state == .idle || $0.state == .loading }) {
            ProgressView("Loading portfolio…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(overview.markets, id: \.market) { model in
                    Section { market(model).compactRow() } header: { CompactHeader(title: model.market.title, detail: model.currency) }
                }
                let movers = HoldingRow.movers(overview.markets.flatMap(\.rows), limit: 5)
                if !movers.isEmpty {
                    Section {
                        // A US and an India holding can have the same number, so the stock tells them apart.
                        ForEach(movers, id: \.stock) { row in
                            HoldingRowView(row: row, isLoading: false, figureLabel: $figureLabel) { openStock(row.stock) }.compactRow()
                        }
                    } header: {
                        CompactHeader(title: "Moved most today",
                                      detail: movers.first.flatMap { RowFigure.shown(figureLabel, in: RowFigure.holding($0, mask: nil))?.label })
                    }
                }
            }
            .listStyle(.insetGrouped)
            .themedScroll()
            .refreshable { await overview.load() }
        }
    }

    @ViewBuilder private func market(_ model: PortfolioViewModel) -> some View {
        switch model.state {
        case let .failed(message) where model.summary == nil:
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
        default:
            if model.isValuing {
                ProgressView("Valuing holdings…")
            } else if let summary = model.valuation?.summary, let totals = summary.totals {
                Button { open(model.market) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        TotalsCard(totals: totals, day: DayChange(rows: model.rows), currency: model.currency, month: summary.latestMonth)
                        AllocationStrip(assets: summary.assets)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the \(model.market.title) portfolio")
            } else {
                Text("No \(model.market.title) entries yet.").foregroundStyle(Theme.muted)
            }
        }
    }
}

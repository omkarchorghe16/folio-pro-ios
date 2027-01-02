import FolioKit
import SwiftUI

/// What the ETFs page opens on: favorites with their last saved price, the largest changes of one trading day and the newest analyses.
struct EtfOverview: View {
    let model: EtfViewModel
    let overview: OverviewModel
    let openType: (Int) -> Void
    let open: (AnalysisSubject) -> Void

    var body: some View {
        if let problem = overview.pricesProblem { OverviewProblem(text: problem) }
        if !model.favoriteEtfs.isEmpty {
            Section("Favorite ETFs") {
                ForEach(model.favoriteEtfs) { etf in
                    let price = overview.prices[etf.symbol]
                    row(etf, price, detail: [etf.name, price.map { "Price of \(IpoView.formatDay($0.priceDate))" }])
                }
            }
        }
        if !model.favoriteTypes.isEmpty {
            Section("Favorite types") {
                ForEach(model.favoriteTypes) { type in
                    let count = model.etfs(in: type).count
                    OverviewRow(title: type.name, value: "\(count) \(count == 1 ? "ETF" : "ETFs")") { openType(type.id) }
                }
            }
        }
        movers("Top risers", overview.movers.risers)
        movers("Top fallers", overview.movers.fallers)
        LatestAnalysesSection(overview: overview, item: model.overview, open: open)
    }

    @ViewBuilder private func movers(_ heading: String, _ prices: [SavedPrice]) -> some View {
        if !prices.isEmpty {
            Section("\(heading), \(IpoView.formatDay(overview.movers.day))") {
                ForEach(prices, id: \.symbol) { price in
                    if let etf = model.catalog.etfs.first(where: { $0.symbol == price.symbol }) { row(etf, price, detail: [etf.name]) }
                }
            }
        }
    }

    private func row(_ etf: Etf, _ price: SavedPrice?, detail: [String?]) -> some View {
        OverviewRow(title: etf.symbol, detail: detail.compactMap { $0 }.joined(separator: " · "),
                    value: PriceFormat.price(price?.price, currency: model.market == .us ? "USD" : "INR"),
                    change: price?.changePercentage) { open(model.subject(of: etf)) }
    }
}

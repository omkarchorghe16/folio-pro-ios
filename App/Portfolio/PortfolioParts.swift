import Charts
import FolioKit
import SwiftUI

/// The value with today's move and the total gain under it.
struct TotalsCard: View {
    let totals: PortfolioTotals
    let day: DayChange?
    let currency: String
    let month: String?
    @Environment(\.amountsHidden) private var amountsHidden

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(amounts.price(totals.currentValue, currency)).font(.title2.bold()).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                if let month { Text("Entries of \(month)").font(.caption2).foregroundStyle(Theme.muted) }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { figures }
                VStack(alignment: .leading, spacing: 4) { figures }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var figures: some View {
        if let day {
            StatColumn(label: "Holdings today", value: "\(amounts.change(day.amount)) (\(PriceFormat.percent(day.percent)))", color: color(day.amount))
        }
        StatColumn(label: "Total gain", value: "\(amounts.change(totals.profit)) (\(PriceFormat.percent(totals.profitPercent)))",
                   color: color(totals.profit))
        StatColumn(label: "Invested", value: amounts.price(totals.investedAmount, currency))
    }

    private func color(_ value: Double) -> Color {
        value > 0 ? Theme.positive : (value < 0 ? Theme.negative : Theme.text)
    }
}

/// What a portfolio is made of, as one bar with a part per asset type and, under it, the names and shares.
struct AllocationStrip: View {
    let assets: [PortfolioAsset]
    var showsLegend = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { space in
                let parts = assets.map { max($0.allocationPercent ?? 0, 0) }
                let total = max(parts.reduce(0, +), 1)
                let room = space.size.width - 2 * CGFloat(max(parts.count { $0 > 0 } - 1, 0))
                HStack(spacing: 2) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                        if part > 0 {
                            Rectangle().fill(Theme.series(index)).frame(width: max(room * part / total, 1))
                        }
                    }
                }
            }
            .frame(height: 8)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .accessibilityHidden(showsLegend)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Allocation: " + assets.map { "\($0.name) \(share($0))" }.joined(separator: ", "))
            if showsLegend {
                FlowLayout(spacing: 10) {
                    ForEach(Array(assets.enumerated()), id: \.element.id) { index, asset in
                        HStack(spacing: 4) {
                            Circle().fill(Theme.series(index)).frame(width: 7, height: 7)
                            Text(asset.name).foregroundStyle(Theme.muted)
                            Text(share(asset)).fontWeight(.medium).monospacedDigit()
                        }
                        .font(.caption)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func share(_ asset: PortfolioAsset) -> String { asset.allocationPercent.map { String(format: "%.1f%%", $0) } ?? "—" }
}

struct AllocationBar: View {
    let name: String
    let percent: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).lineLimit(1)
                Spacer()
                Text(percent.map { String(format: "%.1f%%", $0) } ?? "—").monospacedDigit().foregroundStyle(Theme.muted)
            }
            ProgressView(value: min(max(percent ?? 0, 0), 100), total: 100).tint(Theme.primary)
        }
        .font(.footnote)
        .frame(minHeight: 38)
        .accessibilityElement(children: .combine)
    }
}

/// Invested amount and value by month.
struct GrowthChart: View {
    let history: [PortfolioHistoryPoint]
    @Environment(\.amountsHidden) private var amountsHidden

    var body: some View {
        Chart {
            ForEach(history) { point in
                LineMark(x: .value("Month", point.month), y: .value("Amount", point.currentValue), series: .value("Series", "Value"))
                    .foregroundStyle(Theme.primary)
                LineMark(x: .value("Month", point.month), y: .value("Amount", point.investedAmount), series: .value("Series", "Invested"))
                    .foregroundStyle(Theme.accent)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        .chartYAxis(amountsHidden ? .hidden : .automatic)
        .frame(height: 160)
        .accessibilityLabel("Growth chart")
        .accessibilityValue(summaryText)
        .overlay(alignment: .topLeading) {
            HStack(spacing: 12) {
                Label("Value", systemImage: "circle.fill").foregroundStyle(Theme.primary)
                Label("Invested", systemImage: "circle.fill").foregroundStyle(Theme.accent)
            }
            .labelStyle(.titleAndIcon).font(.caption2)
        }
    }

    private var summaryText: String {
        guard !amountsHidden else { return "Amounts are hidden." }
        guard let first = history.first, let last = history.last else { return "" }
        return "From \(first.month) to \(last.month), value from \(Int(first.currentValue)) to \(Int(last.currentValue))."
    }
}

struct AssetRow: View {
    let asset: PortfolioAsset
    let currency: String
    let color: Color
    @Environment(\.amountsHidden) private var amountsHidden

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        if asset.subAssets.isEmpty {
            summary
        } else {
            DisclosureGroup {
                ForEach(asset.subAssets) { sub in
                    HStack {
                        Text(sub.name).foregroundStyle(Theme.muted)
                        Spacer()
                        Text(amounts.price(sub.currentValue, currency)).monospacedDigit()
                    }
                    .font(.footnote)
                }
            } label: {
                summary
            }
        }
    }

    private var summary: some View {
        HStack {
            Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(asset.name).font(.subheadline.weight(.semibold))
                Text(asset.allocationPercent.map { String(format: "%.1f%% of portfolio", $0) } ?? "—")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(amounts.price(asset.currentValue, currency)).font(.subheadline.weight(.medium)).monospacedDigit()
                Text("\(amounts.change(asset.profit)) (\(PriceFormat.percent(asset.profitPercent)))")
                    .font(.caption).monospacedDigit()
                    .foregroundStyle(asset.profit > 0 ? Theme.positive : (asset.profit < 0 ? Theme.negative : Theme.muted))
            }
        }
        .frame(minHeight: 40)
    }
}

/// One holding on one low row: symbol, quantity and average price, value, and the gain in the badge.
struct HoldingRowView: View {
    let row: HoldingRow
    let isLoading: Bool
    @Binding var figureLabel: String
    let open: () -> Void
    @Environment(\.amountsHidden) private var amountsHidden

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        let figures = RowFigure.holding(row, mask: amountsHidden ? Amounts.mask : nil)
        let figure = RowFigure.shown(figureLabel, in: figures)
        CompactStockRow(symbol: row.holding.symbol, detail: subtitle, value: value, isLoading: row.price == nil && isLoading,
                        figure: figure, open: open) {
            figureLabel = RowFigure.next(after: figure?.label ?? "", in: figures)
        }
    }

    /// The price stands in while the quantity is unknown.
    private var value: String {
        row.currentValue == nil ? PriceFormat.price(row.price, currency: row.holding.currency)
            : amounts.price(row.currentValue, row.holding.currency)
    }

    private var subtitle: String {
        let quantity = row.holding.quantity.map { $0.formatted(.number.precision(.fractionLength(0...4))) + " sh" } ?? "quantity unknown"
        return "\(quantity) · avg \(amounts.price(row.holding.averageCost, row.holding.currency))"
    }
}

extension HoldingRow {
    /// The page of this stock.
    var stock: StockRef {
        let market: WatchlistMarket = holding.currency == "INR" ? .india : .us
        return StockRef(market: market, symbol: WatchlistSymbol.normalized(holding.symbol, market: market), name: holding.name)
    }
}

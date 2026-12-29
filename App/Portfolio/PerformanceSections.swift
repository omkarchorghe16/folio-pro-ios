import FolioKit
import SwiftUI

/// The map of the holdings, the gain or loss of each, how strongly they move with the market, and the growth by month.
struct PerformanceSections: View {
    let rows: [HoldingRow]
    let insights: HoldingInsightsModel
    let history: [PortfolioHistoryPoint]
    let openStock: (StockRef) -> Void
    @Environment(\.amountsHidden) private var amountsHidden

    var body: some View {
        let holdings = insights.valued(rows)
        if holdings.isEmpty {
            NoValuedHoldings()
        } else {
            Section {
                HoldingMapView(holdings: holdings, open: openStock).padding(.vertical, 6).compactRow()
            } header: {
                CompactHeader(title: "Portfolio map", detail: "Size: value, color: gain or loss")
            }
            gains(holdings)
            risk(holdings)
        }
        Section {
            if history.count >= 2 {
                GrowthChart(history: history).padding(.vertical, 6).compactRow()
            } else {
                Text("The chart needs the entries of at least two months.").font(.footnote).foregroundStyle(Theme.muted).compactRow()
            }
        } header: {
            CompactHeader(title: "Growth of entries")
        }
    }

    @ViewBuilder private func gains(_ holdings: [ValuedHolding]) -> some View {
        let amounts = Amounts(hidden: amountsHidden)
        let largest = max(holdings.map { abs($0.profit) }.max() ?? 1, 1)
        Section {
            VStack(spacing: 8) {
                ForEach(holdings.sorted { $0.profit > $1.profit }) { holding in
                    MeterRow(symbol: holding.symbol, text: "\(amounts.change(holding.profit)) (\(PriceFormat.percent(holding.row.profitPercent)))",
                             color: holding.profit > 0 ? Theme.positive : (holding.profit < 0 ? Theme.negative : Theme.text)) {
                        GainBar(fraction: holding.profit / largest)
                    }
                }
            }
            .padding(.vertical, 8)
            .compactRow()
        } header: {
            CompactHeader(title: "Gain and loss by holding", detail: "Together \(amounts.change(holdings.reduce(0) { $0 + $1.profit }))")
        }
    }

    @ViewBuilder private func risk(_ holdings: [ValuedHolding]) -> some View {
        let risk = MarketRisk(holdings, facts: insights.facts)
        Section {
            if insights.isLoading && insights.facts.isEmpty {
                ProgressView("Loading company figures…").compactRow()
            } else {
                Text(betaText(risk)).font(.footnote).padding(.vertical, 6).compactRow()
                VStack(spacing: 8) {
                    ForEach(holdings) { holding in
                        let position = insights.facts[holding.symbol]?.rangePercent(price: holding.row.price)
                        MeterRow(symbol: holding.symbol, text: position.map { "\(Int($0.rounded()))%" } ?? "Not known", color: Theme.text) {
                            RangeDot(percent: position)
                        }
                    }
                }
                .padding(.vertical, 8)
                .compactRow()
            }
        } header: {
            CompactHeader(title: "Risk level", detail: "52-week low to high")
        } footer: {
            if let error = insights.error { Text(error).foregroundStyle(Theme.negative) }
        }
    }

    private func betaText(_ risk: MarketRisk) -> String {
        if insights.market == .india { return "How strongly India stocks move with the market (beta) is not available." }
        guard let beta = risk.beta else { return "No beta is known for these holdings yet." }
        let leftOut = risk.leftOut.isEmpty ? "" : " Left out, no reliable beta: \(risk.leftOut.joined(separator: ", "))."
        return "Beta \(String(format: "%.2f", beta)): when the market moves 1%, these holdings have tended to move about "
            + "\(String(format: "%.1f", beta))%. It covers \(share(risk.covered)) of the value.\(leftOut)"
    }
}

/// Symbol, a small drawing, and the figure at the end, on one low line.
private struct MeterRow<Meter: View>: View {
    let symbol: String
    let text: String
    let color: Color
    @ViewBuilder let meter: Meter
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var symbolWidth: CGFloat = 84
    @ScaledMetric(relativeTo: .footnote) private var textWidth: CGFloat = 132

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Text(symbol).fontWeight(.semibold).oneLine().minimumScaleFactor(0.8).frame(width: isLarge ? nil : symbolWidth, alignment: .leading)
            meter.frame(height: 10).accessibilityHidden(true)
            Text(text).monospacedDigit().foregroundStyle(color).oneLine().minimumScaleFactor(0.7)
                .frame(width: isLarge ? nil : textWidth, alignment: .trailing)
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
    }
}

/// A loss goes left of the middle, a gain right.
private struct GainBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { space in
            let half = space.size.width / 2
            let length = half * min(abs(fraction), 1)
            Capsule().fill(Theme.buttonFill).frame(height: 6).offset(y: 2)
            Capsule().fill(fraction < 0 ? Theme.negative : Theme.positive).frame(width: length, height: 6)
                .offset(x: fraction < 0 ? half - length : half, y: 2)
            Rectangle().fill(Theme.muted).frame(width: 1).offset(x: half)
        }
    }
}

private struct RangeDot: View {
    let percent: Double?

    var body: some View {
        GeometryReader { space in
            Capsule().fill(Theme.buttonFill).frame(height: 4).offset(y: 3)
            if let percent {
                Circle().fill(Theme.primary).frame(width: 10, height: 10).offset(x: (space.size.width - 10) * percent / 100)
            }
        }
    }
}

/// Every holding as a box: its area is the value, its color the gain or loss. A tap opens the stock.
struct HoldingMapView: View {
    let holdings: [ValuedHolding]
    let open: (StockRef) -> Void
    private static let aspect = 1.6
    /// A gain or loss of this many percent, or more, has the full color.
    private static let fullColorAt = 25.0

    var body: some View {
        GeometryReader { space in
            ForEach(MapTile.layOut(holdings, aspect: Self.aspect)) { tile in
                let width = space.size.width * tile.width, height = space.size.height * tile.height
                Button { open(tile.holding.row.stock) } label: { box(tile, width: width, height: height) }
                    .buttonStyle(.plain)
                    .offset(x: space.size.width * tile.left, y: space.size.height * tile.top)
                    .accessibilityLabel("\(tile.holding.symbol), \(share(tile.holding.share)) of the value, "
                                        + PriceFormat.percent(tile.holding.row.profitPercent))
            }
        }
        .aspectRatio(Self.aspect, contentMode: .fit)
    }

    private func box(_ tile: MapTile, width: CGFloat, height: CGFloat) -> some View {
        let gain = tile.holding.row.profitPercent ?? 0
        // Kept under half strength, so that the text stays readable.
        let strength = min(abs(gain) / Self.fullColorAt, 1) * 0.45
        return VStack(spacing: 0) {
            if width > 34, height > 18 {
                Text(tile.holding.symbol).font(.caption.weight(.semibold))
                if height > 36 { Text(PriceFormat.percent(tile.holding.row.profitPercent)).font(.caption2).monospacedDigit() }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .foregroundStyle(Theme.text)
        .frame(width: max(width - 2, 1), height: max(height - 2, 1))
        .background((gain < 0 ? Theme.negative : Theme.positive).opacity(strength))
        .background(Theme.buttonFill)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .contentShape(Rectangle())
    }
}

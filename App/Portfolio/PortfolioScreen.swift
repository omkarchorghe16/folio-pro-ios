import Charts
import FolioKit
import SwiftUI

/// The Portfolio tab: an overview of both markets, or one market in detail (totals, growth, allocation, sectors, holdings
/// with live prices). Read only for now.
struct PortfolioScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            if let service = environment.makePortfolioService(), let marketData = environment.makeMarketDataService() {
                PortfolioContent(service: service, marketData: marketData)
                    .id(environment.revision)
            } else {
                ContentUnavailableView {
                    Label("No backend address", systemImage: "network.slash")
                } description: {
                    Text("Set the address of the backend under More, Environment, or switch on demo data.")
                }
                .navigationTitle("Portfolio")
            }
        }
    }
}

private enum PortfolioMode: Hashable {
    case overview
    case market(WatchlistMarket)

    static let all: [PortfolioMode] = [.overview, .market(.us), .market(.india)]
    var title: String {
        switch self {
        case .overview: "Overview"
        case let .market(market): market.title
        }
    }
}

private struct PortfolioContent: View {
    @State private var overview: PortfolioOverviewModel
    @State private var mode: PortfolioMode = .overview
    @State private var basis: AllocationBasis = .currentValue

    init(service: any PortfolioServicing, marketData: any MarketDataServicing) {
        _overview = State(initialValue: PortfolioOverviewModel(service: service, marketData: marketData))
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("View", selection: $mode) {
                ForEach(PortfolioMode.all, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .top])
            .padding(.bottom, 8)

            switch mode {
            case .overview: OverviewList(overview: overview)
            case let .market(market): MarketList(model: overview.model(for: market), basis: $basis)
            }
        }
        .background(Theme.background)
        .navigationTitle("Portfolio")
        .navigationBarTitleDisplayMode(.inline)
        .task { if overview.markets.allSatisfy({ $0.state == .idle }) { await overview.load() } }
    }
}

/// Both markets side by side: value, profit and allocation of each, each in its own currency.
private struct OverviewList: View {
    let overview: PortfolioOverviewModel

    var body: some View {
        if overview.markets.allSatisfy({ $0.state == .idle || $0.state == .loading }) {
            ProgressView("Loading portfolio…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(overview.markets, id: \.market) { model in
                    Section(model.market.title + " · " + model.currency) {
                        switch model.state {
                        case let .failed(message) where model.summary == nil:
                            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                                .listRowBackground(Theme.panel)
                        default:
                            if let totals = model.summary?.totals {
                                TotalsCard(totals: totals, currency: model.currency, month: model.summary?.latestMonth)
                                    .listRowBackground(Theme.panel)
                                ForEach(model.summary?.assets ?? []) { asset in
                                    AllocationBar(name: asset.name, percent: asset.allocationPercent)
                                        .listRowBackground(Theme.panel)
                                }
                            } else {
                                Text("No \(model.market.title) entries yet.").foregroundStyle(Theme.muted)
                                    .listRowBackground(Theme.panel)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .themedScroll()
            .refreshable { await overview.load() }
        }
    }
}

private struct AllocationBar: View {
    let name: String
    let percent: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                Spacer()
                Text(percent.map { String(format: "%.1f%%", $0) } ?? "—").monospacedDigit().foregroundStyle(Theme.muted)
            }
            ProgressView(value: min(max(percent ?? 0, 0), 100), total: 100).tint(Theme.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One market in detail: totals, growth chart, allocation, sector allocation and holdings.
private struct MarketList: View {
    let model: PortfolioViewModel
    @Binding var basis: AllocationBasis

    var body: some View {
        switch model.state {
        case .idle, .loading:
            ProgressView("Loading portfolio…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message) where model.summary == nil:
            ContentUnavailableView {
                Label("Portfolio unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
            }
        case .loaded where model.isEmpty:
            ContentUnavailableView("Nothing recorded", systemImage: "tray",
                                   description: Text("No \(model.market.title) portfolio entries or holdings yet."))
        default:
            list
        }
    }

    private var list: some View {
        List {
            if let totals = model.summary?.totals {
                Section {
                    TotalsCard(totals: totals, currency: model.currency, month: model.summary?.latestMonth)
                        .listRowBackground(Theme.panel)
                }
            }
            if let history = model.summary?.history, history.count >= 2 {
                Section("Growth") {
                    GrowthChart(history: history).listRowBackground(Theme.panel)
                }
            }
            if let assets = model.summary?.assets, !assets.isEmpty {
                Section("Allocation") {
                    ForEach(assets) { asset in
                        AssetRow(asset: asset, currency: model.currency).listRowBackground(Theme.panel)
                    }
                }
            }
            if !model.holdings.isEmpty {
                sectorSection
                Section {
                    ForEach(model.rows) { row in
                        HoldingRowView(row: row, isLoading: model.isUpdatingPrices).listRowBackground(Theme.panel)
                    }
                } header: {
                    Text("Stock holdings")
                } footer: {
                    holdingsFooter
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    @ViewBuilder private var sectorSection: some View {
        let allocation = SectorAllocation(rows: model.rows, basis: basis)
        Section {
            Picker("Basis", selection: $basis) {
                ForEach(AllocationBasis.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Theme.panel)
            if allocation.slices.isEmpty {
                Text("No holding has a \(basis == .invested ? "quantity" : "price and quantity") yet.")
                    .foregroundStyle(Theme.muted).listRowBackground(Theme.panel)
            }
            ForEach(allocation.slices) { slice in
                DisclosureGroup {
                    ForEach(slice.holdings) { holding in
                        HStack {
                            Text(holding.symbol).foregroundStyle(Theme.muted)
                            Spacer()
                            Text(PriceFormat.price(holding.amount, currency: model.currency)).monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                } label: {
                    AllocationBar(name: slice.name, percent: slice.share)
                }
                .listRowBackground(Theme.panel)
            }
        } header: {
            Text("Sector allocation")
        } footer: {
            if !allocation.leftOut.isEmpty {
                Text("Left out, without the needed figures: \(allocation.leftOut.joined(separator: ", ")).")
            }
        }
    }

    @ViewBuilder private var holdingsFooter: some View {
        if let error = model.priceError {
            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
        } else if let totals = model.holdingTotals {
            Text("Holdings value \(PriceFormat.price(totals.currentValue, currency: model.currency)), profit \(PriceFormat.change(totals.profit)) "
                 + "(\(PriceFormat.percent(totals.profitPercent))) over \(totals.valuedCount) of \(totals.count) stocks with a price and quantity.")
        }
    }
}

/// Invested amount and value by month.
private struct GrowthChart: View {
    let history: [PortfolioHistoryPoint]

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
        guard let first = history.first, let last = history.last else { return "" }
        return "From \(first.month) to \(last.month), value from \(Int(first.currentValue)) to \(Int(last.currentValue))."
    }
}

/// Invested, current value and profit of the latest month.
private struct TotalsCard: View {
    let totals: PortfolioTotals
    let currency: String
    let month: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(month.map { "Value, \($0)" } ?? "Value").font(.caption).foregroundStyle(Theme.muted)
            Text(PriceFormat.price(totals.currentValue, currency: currency)).font(.largeTitle.bold()).monospacedDigit()
            HStack {
                Text("Invested \(PriceFormat.price(totals.investedAmount, currency: currency))").foregroundStyle(Theme.muted)
                Spacer()
                Text("\(PriceFormat.change(totals.profit)) (\(PriceFormat.percent(totals.profitPercent)))")
                    .foregroundStyle(totals.profit >= 0 ? Theme.positive : Theme.negative)
            }
            .font(.subheadline).monospacedDigit()
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct AssetRow: View {
    let asset: PortfolioAsset
    let currency: String

    var body: some View {
        if asset.subAssets.isEmpty {
            summary
        } else {
            DisclosureGroup {
                ForEach(asset.subAssets) { sub in
                    HStack {
                        Text(sub.name).foregroundStyle(Theme.muted)
                        Spacer()
                        Text(PriceFormat.price(sub.currentValue, currency: currency)).monospacedDigit()
                    }
                    .font(.subheadline)
                }
            } label: {
                summary
            }
        }
    }

    private var summary: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(asset.name).font(.headline)
                Text(asset.allocationPercent.map { String(format: "%.1f%% of portfolio", $0) } ?? "—")
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(PriceFormat.price(asset.currentValue, currency: currency)).font(.headline).monospacedDigit()
                Text("\(PriceFormat.change(asset.profit)) (\(PriceFormat.percent(asset.profitPercent)))")
                    .font(.caption).monospacedDigit()
                    .foregroundStyle(asset.profit > 0 ? Theme.positive : (asset.profit < 0 ? Theme.negative : Theme.muted))
            }
        }
    }
}

private struct HoldingRowView: View {
    let row: HoldingRow
    let isLoading: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.holding.symbol).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if row.price == nil && isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Text(PriceFormat.price(row.currentValue ?? row.price, currency: row.holding.currency)).font(.headline).monospacedDigit()
                    Text(profitText).font(.caption).monospacedDigit().foregroundStyle(profitColor)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let quantity = row.holding.quantity.map { $0.formatted(.number.precision(.fractionLength(0...4))) + " sh" } ?? "quantity unknown"
        return "\(quantity) · avg \(PriceFormat.price(row.holding.averageCost, currency: row.holding.currency))"
    }

    private var profitText: String {
        row.profit != nil
            ? "\(PriceFormat.change(row.profit)) (\(PriceFormat.percent(row.profitPercent)))"
            : PriceFormat.percent(row.profitPercent)
    }

    private var profitColor: Color {
        guard let percent = row.profitPercent, percent != 0 else { return Theme.muted }
        return percent > 0 ? Theme.positive : Theme.negative
    }
}

#Preview {
    PortfolioScreen().environment(AppEnvironmentModel(store: DemoSettingsStore())).preferredColorScheme(.dark)
}

import FolioKit
import SwiftUI

/// The Portfolio tab: totals, allocation by asset type, and stock holdings with live prices. Read only for now.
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

private struct PortfolioContent: View {
    @State private var model: PortfolioViewModel

    init(service: any PortfolioServicing, marketData: any MarketDataServicing) {
        _model = State(initialValue: PortfolioViewModel(service: service, marketData: marketData))
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Market", selection: marketBinding) {
                ForEach(WatchlistMarket.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .top])
            .padding(.bottom, 8)

            content
        }
        .background(Theme.background)
        .navigationTitle("Portfolio")
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.state == .idle { await model.load() } }
    }

    @ViewBuilder private var content: some View {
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
            if let assets = model.summary?.assets, !assets.isEmpty {
                Section("Allocation") {
                    ForEach(assets) { asset in
                        AssetRow(asset: asset, currency: model.currency).listRowBackground(Theme.panel)
                    }
                }
            }
            if !model.holdings.isEmpty {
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

    @ViewBuilder private var holdingsFooter: some View {
        if let error = model.priceError {
            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
        } else if let totals = model.holdingTotals {
            Text("Holdings value \(PriceFormat.price(totals.currentValue, currency: model.currency)), profit \(PriceFormat.change(totals.profit)) "
                 + "(\(PriceFormat.percent(totals.profitPercent))) over \(totals.valuedCount) of \(totals.count) stocks with a price and quantity.")
        }
    }

    private var marketBinding: Binding<WatchlistMarket> {
        Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } })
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

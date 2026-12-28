import Charts
import FolioKit
import SwiftUI

/// The Portfolio tab: an overview of both markets, or one market in detail (totals, growth, allocation, sectors, holdings
/// with live prices), with editing of the month's amounts and of the holdings.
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
    @State private var amountsHidden = false
    @State private var editsEntries: PortfolioViewModel?
    @Environment(AppEnvironmentModel.self) private var environment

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
            case let .market(market): MarketList(model: overview.model(for: market), basis: $basis) { editsEntries = $0 }
            }
        }
        .background(Theme.background)
        .task {
            // The account's "hide amounts when the app opens" choice (Settings); the eye button still toggles it.
            if let service = environment.makePreferencesService(), let saved = try? await service.preferences(), saved.hideAmounts {
                amountsHidden = true
            }
        }
        .navigationTitle("Portfolio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(amountsHidden ? "Show amounts" : "Hide amounts", systemImage: amountsHidden ? "eye.slash" : "eye") {
                    amountsHidden.toggle()
                }
            }
            if case let .market(market) = mode {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Update portfolio", systemImage: "square.and.pencil") { editsEntries = overview.model(for: market) }
                }
            }
        }
        .environment(\.amountsHidden, amountsHidden)
        .popup(item: $editsEntries) { model in
            EntryEditorSheet(service: model.service, market: model.market) { await model.entriesSaved(retyped: $0) }
        }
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
                            if model.isValuing {
                                ProgressView("Valuing holdings…").listRowBackground(Theme.panel)
                            } else if let summary = model.valuation?.summary, let totals = summary.totals {
                                TotalsCard(totals: totals, currency: model.currency, month: summary.latestMonth)
                                    .listRowBackground(Theme.panel)
                                ForEach(summary.assets) { asset in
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
    let onUpdate: (PortfolioViewModel) -> Void
    @Environment(AppEnvironmentModel.self) private var environment
    @Environment(\.amountsHidden) private var amountsHidden
    @State private var holdingForm: HoldingFormModel?
    @State private var deletes: StockHolding?

    var body: some View {
        content
            .popup(item: $holdingForm) { form in
                HoldingEditorSheet(model: form) { await model.load() }
            }
            .confirmPopup("Delete \(deletes?.symbol ?? "this holding")?", isPresented: Binding(
                get: { deletes != nil }, set: { if !$0 { deletes = nil } }), confirmTitle: "Delete holding", role: .destructive) {
                if let holding = deletes { Task { await model.deleteHolding(id: holding.id) } }
            }
    }

    private func openHolding(_ holding: StockHolding? = nil) {
        guard let symbols = environment.makeSymbolSearchService(), let sectors = environment.makeSectorsService() else { return }
        holdingForm = HoldingFormModel(service: model.service, symbols: symbols, sectors: sectors, finder: environment.makeHoldingSectorFinder(),
                                       market: model.market, holding: holding)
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
            ContentUnavailableView {
                Label("Nothing recorded", systemImage: "tray")
            } description: {
                Text("No \(model.market.title) portfolio entries or holdings yet.")
            } actions: {
                Button("Update portfolio") { onUpdate(model) }.buttonStyle(.borderedProminent)
                Button("Add holding") { openHolding() }
            }
        default:
            list
        }
    }

    private var list: some View {
        let valuation = model.valuation
        return List {
            if let error = model.actionError {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                    .listRowBackground(Theme.panel)
            }
            if model.isValuing {
                ProgressView("Valuing holdings…").listRowBackground(Theme.panel)
            } else if let valuation {
                valueSections(valuation)
            }
            if !model.holdings.isEmpty { sectorSection }
            holdingsSection
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    @ViewBuilder private func valueSections(_ valuation: PortfolioValuation) -> some View {
        let summary = valuation.summary
        if let totals = summary.totals {
            Section {
                TotalsCard(totals: totals, currency: model.currency, month: summary.latestMonth)
                    .listRowBackground(Theme.panel)
            } footer: {
                if !valuation.notes.isEmpty { Text(valuation.notes.joined(separator: " ")) }
            }
        }
        if summary.history.count >= 2 {
            Section("Growth of entries") {
                GrowthChart(history: summary.history).listRowBackground(Theme.panel)
            }
        }
        if !summary.assets.isEmpty {
            Section("Allocation") {
                ForEach(summary.assets) { asset in
                    VStack(alignment: .leading, spacing: 8) {
                        AssetRow(asset: asset, currency: model.currency)
                        if let type = HeldAssetType(rawValue: asset.assetType), let source = valuation.sources[type],
                           source.hasHoldingsValue, source.hasTypedAmount {
                            sourcePicker(type, usesHoldings: source.usesHoldings)
                        }
                    }
                    .listRowBackground(Theme.panel)
                }
            }
        }
    }

    private func sourcePicker(_ type: HeldAssetType, usesHoldings: Bool) -> some View {
        Picker("\(type.name) amount", selection: Binding(
            get: { usesHoldings },
            set: { fromHoldings in Task { await model.setManual(assetType: type.rawValue, manual: !fromHoldings) } })) {
            Text("From holdings").tag(true)
            Text("Typed amount").tag(false)
        }
        .pickerStyle(.segmented)
    }

    private var holdingsSection: some View {
        Section {
            ForEach(model.rows) { row in
                Button { openHolding(row.holding) } label: {
                    HoldingRowView(row: row, isLoading: model.isUpdatingPrices)
                }
                .foregroundStyle(.primary)
                .accessibilityHint("Edits the holding")
                .swipeActions(allowsFullSwipe: false) {
                    Button("Delete", role: .destructive) { deletes = row.holding }
                }
                .listRowBackground(Theme.panel)
            }
            Button("Add holding", systemImage: "plus") { openHolding() }.listRowBackground(Theme.panel)
        } header: {
            Text("Stock holdings")
        } footer: {
            holdingsFooter
        }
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
                            Text(Amounts(hidden: amountsHidden).price(holding.amount, model.currency)).monospacedDigit()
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
            let amounts = Amounts(hidden: amountsHidden)
            Text("Holdings value \(amounts.price(totals.currentValue, model.currency)), profit \(amounts.change(totals.profit)) "
                 + "(\(PriceFormat.percent(totals.profitPercent))) over \(totals.valuedCount) of \(totals.count) stocks with a price and quantity.")
        }
    }
}

/// Invested amount and value by month.
private struct GrowthChart: View {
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

/// Invested, current value and profit of the latest month.
private struct TotalsCard: View {
    let totals: PortfolioTotals
    let currency: String
    let month: String?
    @Environment(\.amountsHidden) private var amountsHidden

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(month.map { "Value, entries of \($0)" } ?? "Value").font(.caption).foregroundStyle(Theme.muted)
            Text(amounts.price(totals.currentValue, currency)).font(.largeTitle.bold()).monospacedDigit()
            HStack {
                Text("Invested \(amounts.price(totals.investedAmount, currency))").foregroundStyle(Theme.muted)
                Spacer()
                Text("\(amounts.change(totals.profit)) (\(PriceFormat.percent(totals.profitPercent)))")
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
                Text(amounts.price(asset.currentValue, currency)).font(.headline).monospacedDigit()
                Text("\(amounts.change(asset.profit)) (\(PriceFormat.percent(asset.profitPercent)))")
                    .font(.caption).monospacedDigit()
                    .foregroundStyle(asset.profit > 0 ? Theme.positive : (asset.profit < 0 ? Theme.negative : Theme.muted))
            }
        }
    }
}

private struct HoldingRowView: View {
    let row: HoldingRow
    let isLoading: Bool
    @Environment(\.amountsHidden) private var amountsHidden

    private var amounts: Amounts { Amounts(hidden: amountsHidden) }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.holding.symbol).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if row.price == nil && isLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Text(row.currentValue == nil ? PriceFormat.price(row.price, currency: row.holding.currency) : amounts.price(row.currentValue, row.holding.currency)).font(.headline).monospacedDigit()
                    Text(profitText).font(.caption).monospacedDigit().foregroundStyle(profitColor)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let quantity = row.holding.quantity.map { $0.formatted(.number.precision(.fractionLength(0...4))) + " sh" } ?? "quantity unknown"
        return "\(quantity) · avg \(amounts.price(row.holding.averageCost, row.holding.currency))"
    }

    private var profitText: String {
        row.profit != nil
            ? "\(amounts.change(row.profit)) (\(PriceFormat.percent(row.profitPercent)))"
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

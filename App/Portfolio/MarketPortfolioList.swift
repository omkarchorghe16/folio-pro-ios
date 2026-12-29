import FolioKit
import SwiftUI

/// One market in detail: the totals, then one part at a time (holdings, allocation or growth), so nothing is far down the page.
struct MarketPortfolioList: View {
    let model: PortfolioViewModel
    let onUpdate: (PortfolioViewModel) -> Void
    let openStock: (StockRef) -> Void

    private enum Part: String, CaseIterable, Identifiable {
        case holdings = "Holdings", allocation = "Allocation", growth = "Growth"
        var id: String { rawValue }
    }

    @State private var part = Part.holdings
    @State private var basis: AllocationBasis = .currentValue
    @AppStorage("folio.holdingFigure") private var figureLabel = ""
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
                    .compactRow()
            }
            Section {
                if model.isValuing {
                    ProgressView("Valuing holdings…").compactRow()
                } else if let valuation, let totals = valuation.summary.totals {
                    TotalsCard(totals: totals, day: DayChange(rows: model.rows), currency: model.currency, month: valuation.summary.latestMonth)
                        .padding(.vertical, 6)
                        .compactRow()
                }
                Picker("Part", selection: $part) {
                    ForEach(Part.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .compactRow()
            }
            switch part {
            case .holdings: holdingsSection
            case .allocation:
                if !model.isValuing, let valuation { assetSection(valuation) }
                if !model.holdings.isEmpty { sectorSection }
            case .growth: growthSection(valuation?.summary.history ?? [])
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    private func growthSection(_ history: [PortfolioHistoryPoint]) -> some View {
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

    @ViewBuilder private func assetSection(_ valuation: PortfolioValuation) -> some View {
        let assets = valuation.summary.assets
        if !assets.isEmpty {
            Section {
                AllocationStrip(assets: assets, showsLegend: false).padding(.vertical, 8).compactRow()
                ForEach(Array(assets.enumerated()), id: \.element.id) { index, asset in
                    HStack(spacing: 8) {
                        AssetRow(asset: asset, currency: model.currency, color: Theme.series(index))
                        if let type = HeldAssetType(rawValue: asset.assetType), let source = valuation.sources[type],
                           source.hasHoldingsValue, source.hasTypedAmount {
                            sourceMenu(type, usesHoldings: source.usesHoldings)
                        }
                    }
                    .compactRow()
                }
            } header: {
                CompactHeader(title: "By type")
            } footer: {
                if !valuation.notes.isEmpty { Text(valuation.notes.joined(separator: " ")) }
            }
        }
    }

    /// Whether Stocks or ETFs count with the holdings' value or with the amount typed for the month.
    private func sourceMenu(_ type: HeldAssetType, usesHoldings: Bool) -> some View {
        Menu {
            Picker("\(type.name) amount", selection: Binding(
                get: { usesHoldings },
                set: { fromHoldings in Task { await model.setManual(assetType: type.rawValue, manual: !fromHoldings) } })) {
                Text("From holdings").tag(true)
                Text("Typed amount").tag(false)
            }
        } label: {
            Image(systemName: "slider.horizontal.3").foregroundStyle(Theme.primary)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("\(type.name) amount: \(usesHoldings ? "from holdings" : "typed amount")")
    }

    private var holdingsSection: some View {
        Section {
            ForEach(model.rows) { row in
                HoldingRowView(row: row, isLoading: model.isUpdatingPrices, figureLabel: $figureLabel) { openStock(row.stock) }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Delete", systemImage: "trash") { deletes = row.holding }.tint(Theme.negative)
                        Button("Edit", systemImage: "pencil") { openHolding(row.holding) }.tint(Theme.primary)
                    }
                    .contextMenu {
                        Button("Edit holding", systemImage: "pencil") { openHolding(row.holding) }
                        Button("Delete holding", systemImage: "trash", role: .destructive) { deletes = row.holding }
                    }
                    .compactRow()
            }
            Button("Add holding", systemImage: "plus") { openHolding() }.buttonStyle(.compact).compactRow()
        } header: {
            CompactHeader(title: "\(model.rows.count) \(model.rows.count == 1 ? "holding" : "holdings")",
                          detail: model.rows.first.flatMap { RowFigure.shown(figureLabel, in: RowFigure.holding($0, mask: nil))?.label })
        } footer: {
            holdingsFooter
        }
    }

    @ViewBuilder private var sectorSection: some View {
        let allocation = SectorAllocation(rows: model.rows, basis: basis)
        Section {
            if allocation.slices.isEmpty {
                Text("No holding has a \(basis == .invested ? "quantity" : "price and quantity") yet.")
                    .foregroundStyle(Theme.muted).compactRow()
            }
            ForEach(allocation.slices) { slice in
                DisclosureGroup {
                    ForEach(slice.holdings) { holding in
                        HStack {
                            Text(holding.symbol).foregroundStyle(Theme.muted)
                            Spacer()
                            Text(Amounts(hidden: amountsHidden).price(holding.amount, model.currency)).monospacedDigit()
                        }
                        .font(.footnote)
                    }
                } label: {
                    AllocationBar(name: slice.name, percent: slice.share)
                }
                .compactRow()
            }
        } header: {
            HStack {
                CompactHeader(title: "By sector")
                Menu {
                    Picker("Basis", selection: $basis) { ForEach(AllocationBasis.allCases) { Text($0.rawValue).tag($0) } }
                } label: {
                    HStack(spacing: 3) {
                        Text(basis.rawValue)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.caption).textCase(nil).frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Sector allocation by \(basis.rawValue)")
            }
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

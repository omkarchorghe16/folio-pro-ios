import FolioKit
import SwiftUI

/// The person's mutual funds: what they hold, what they sold, where the money is and habits that cost money, one part at a time.
struct OwnFundsScreen: View {
    let model: OwnFundsModel
    /// The India stocks, for the companies held both ways; loaded when the split is opened.
    let stocks: PortfolioViewModel?
    /// Off where the person came from the page with all funds.
    var offersSearch = true
    /// Nil until the account's choice is known; hidden until then.
    @State var amountsHidden: Bool?
    @State private var part = Part.held
    @State private var position: PositionLink?
    @State private var sale: SaleLink?
    @State private var findsFund = false
    @AppStorage("folio.fundFigure") private var figureLabel = ""
    @Environment(AppEnvironmentModel.self) private var environment

    private enum Part: String, CaseIterable, Identifiable {
        case held = "Funds", split = "Split", sold = "Sold", patterns = "Patterns"
        var id: String { rawValue }
    }

    struct PositionLink: Hashable { let id: String }
    struct SaleLink: Hashable { let id: Int }

    private var isHidden: Bool { amountsHidden ?? true }
    private var amounts: Amounts { Amounts(hidden: isHidden) }

    var body: some View {
        content
            .background(Theme.background)
            .navigationTitle("Your mutual funds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isHidden ? "Show amounts" : "Hide amounts", systemImage: isHidden ? "eye.slash" : "eye") { amountsHidden = !isHidden }
                }
            }
            .task {
                if amountsHidden == nil, let saved = try? await environment.makePreferencesService()?.preferences() {
                    amountsHidden = saved.hideAmounts
                }
            }
            .task { if model.state != .loaded { await model.load() } }
            .task(id: part) { if part == .split, let stocks, stocks.state != .loaded { await stocks.load() } }
            .onChange(of: findsFund) { if !findsFund { Task { await model.load() } } }
            // A pushed page does not take over what this page sets for its content.
            .navigationDestination(item: $position) { FundPositionScreen(model: model, id: $0.id).environment(\.amountsHidden, isHidden) }
            .navigationDestination(item: $sale) { FundSaleScreen(model: model, id: $0.id).environment(\.amountsHidden, isHidden) }
            .navigationDestination(isPresented: $findsFund) { MutualFundsScreen() }
            .environment(\.amountsHidden, isHidden)
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading:
            ProgressView("Loading your mutual funds…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message):
            ContentUnavailableView {
                Label("Mutual funds unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.prominentButton()
            }
        case .loaded where model.isEmpty:
            ContentUnavailableView {
                Label("Nothing saved yet", systemImage: "tray")
            } description: {
                Text("Open a fund and choose Buy to save a SIP or a lump sum.")
            } actions: {
                if canSearch { Button("Find a fund") { findsFund = true }.prominentButton() }
            }
        default:
            list
        }
    }

    private var canSearch: Bool { offersSearch && environment.switches.isOn("mutual-funds") }

    private var list: some View {
        List {
            OwnFundsProblems(model: model)
            Section {
                FundTotalsCard(model: model).padding(.vertical, 6).compactRow()
                Picker("Part", selection: $part) { ForEach(Part.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).compactRow()
            }
            switch part {
            case .held: heldSection
            case .split: FundSplitSections(model: model, stocks: stocks)
            case .sold: soldSections
            case .patterns: patternSections
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    // MARK: Funds

    private var heldSection: some View {
        Section {
            ForEach(model.positions) { one in
                let figures = amounts.gains(one.gain, yearlyReturn: one.yearlyReturn)
                let figure = RowFigure.shown(figureLabel, in: figures)
                CompactStockRow(symbol: one.name, detail: "\(one.plan.plan == .regular ? "Regular plan, invested" : "Invested") \(amounts.rupees(one.invested))",
                                value: amounts.rupees(one.currentValue), isLoading: one.fund == nil && model.isLoadingFunds, figure: figure,
                                open: { position = PositionLink(id: one.id) }) {
                    figureLabel = RowFigure.next(after: figure?.label ?? "", in: figures)
                }
                .compactRow()
            }
            if canSearch { Button("Find a fund to add", systemImage: "plus") { findsFund = true }.buttonStyle(.compact).compactRow() }
        } header: {
            CompactHeader(title: "\(model.positions.count) \(model.positions.count == 1 ? "fund" : "funds")", detail: badgeName)
        } footer: {
            Text(heldNote)
        }
    }

    /// What the badges show.
    private var badgeName: String? { RowFigure.shown(figureLabel, in: amounts.gains(model.totals.gain, yearlyReturn: nil))?.label }

    private var heldNote: String {
        var text = model.positions.isEmpty ? "You hold no mutual funds now." : "Valued with the latest NAV. The yearly return is shown once the first "
            + "purchase is a year old and every date is known. Units worked out from past NAVs can differ slightly from your statement."
        if !model.isLoadingFunds, model.totals.notValued >= 1 {
            text += " Value and profit leave out \(amounts.rupees(model.totals.notValued)) whose units or NAV are not known."
        }
        return text
    }

    // MARK: Sold

    @ViewBuilder private var soldSections: some View {
        if model.sold.isEmpty {
            Section { Text("You have not sold a fund yet. Open a fund and choose Sell.").font(.footnote).foregroundStyle(Theme.muted).compactRow() }
        } else {
            Section {
                HStack(spacing: 12) {
                    StatColumn(label: "Profit from sales", value: amounts.rupeesChange(model.soldTotals.gain.profit), color: .gain(model.soldTotals.gain.profit))
                    StatColumn(label: "Received", value: amounts.rupees(model.soldTotals.received))
                    StatColumn(label: "Cost", value: amounts.rupees(model.soldTotals.cost))
                }
                .padding(.vertical, 4)
                .compactRow()
            }
            Section {
                ForEach(model.sold) { one in
                    let figures = amounts.gains(one.gain, yearlyReturn: one.yearlyReturn)
                    let figure = RowFigure.shown(figureLabel, in: figures)
                    CompactStockRow(symbol: one.sale.fundName, detail: "Sold \(FundDay.shown(one.sale.saleDate))",
                                    value: amounts.rupees(one.sale.amount), figure: figure, open: { sale = SaleLink(id: one.id) }) {
                        figureLabel = RowFigure.next(after: figure?.label ?? "", in: figures)
                    }
                    .compactRow()
                }
            } header: {
                CompactHeader(title: "\(model.sold.count) \(model.sold.count == 1 ? "sale" : "sales")", detail: badgeName)
            } footer: {
                Text("Before tax. The oldest units count as sold first."
                     + (!model.isLoadingFunds && model.soldTotals.withoutCost > 0
                        ? " The totals leave out \(amounts.rupees(model.soldTotals.withoutCost)) received for units whose purchase is not known." : ""))
            }
        }
    }

    // MARK: Patterns

    @ViewBuilder private var patternSections: some View {
        if model.isLoadingFunds {
            Section { ProgressView("Loading the latest NAVs…").compactRow() }
        } else {
            ForEach(model.patterns { amounts.rupees($0) }) { FundPatternSection(pattern: $0) }
            Section {} footer: { Text("Facts from your own funds to learn from, not advice. Tap one to see the funds behind it.") }
        }
    }
}

/// What could not be loaded or changed, above the figures it affects.
struct OwnFundsProblems: View {
    let model: OwnFundsModel

    var body: some View {
        let problems = [
            model.actionError, model.salesError,
            model.failedFunds.isEmpty ? nil : "No value, because the details could not be loaded: \(model.failedFunds.joined(separator: ", ")).",
            model.withoutPastNavs.isEmpty ? nil : "Units are missing, because past NAVs could not be read: \(model.withoutPastNavs.joined(separator: ", ")).",
        ].compactMap { $0 }
        if !problems.isEmpty {
            Section {
                ForEach(problems, id: \.self) {
                    Label($0, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.negative).compactRow()
                }
                Button("Try again") { Task { await model.load() } }.buttonStyle(.compact).compactRow()
            }
        }
    }
}

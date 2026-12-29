import FolioKit
import SwiftUI

/// One stock: price, ranges, the watchlists that hold it, saved figures, the company and research links.
struct StockScreen: View {
    let stock: StockRef
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let stockData = environment.makeStockDataService(), let watchlists = environment.makeWatchlistsService() {
            StockContent(model: StockPageViewModel(stock: stock, stockData: stockData, watchlists: watchlists))
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct StockContent: View {
    @State private var model: StockPageViewModel
    @State private var holdingForm: HoldingFormModel?
    @State private var addedToPortfolio = false
    @State private var showsAnalysis = false
    @Environment(AppEnvironmentModel.self) private var environment

    init(model: @autoclosure @escaping () -> StockPageViewModel) {
        _model = State(wrappedValue: model())
    }

    var body: some View {
        content
            .background(Theme.background)
            .navigationTitle(model.stock.symbol)
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.load() }
            .navigationDestination(isPresented: $showsAnalysis) { AnalysisScreen(subject: model.analysisSubject) }
            .popup(item: $holdingForm) { form in
                HoldingEditorSheet(model: form) { addedToPortfolio = true }
            }
    }

    /// Records shares the person bought; nothing is ordered anywhere.
    private func addToPortfolio() {
        guard let portfolio = environment.makePortfolioService(), let symbols = environment.makeSymbolSearchService(),
              let sectors = environment.makeSectorsService() else { return }
        addedToPortfolio = false
        holdingForm = HoldingFormModel(service: portfolio, symbols: symbols, sectors: sectors,
                                       finder: environment.makeHoldingSectorFinder(), market: model.stock.market, preset: model.symbolMatch)
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ProgressView("Loading the stock…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message):
            ContentUnavailableView {
                Label("Stock unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
            }
        case .loaded:
            list
        }
    }

    private var list: some View {
        List {
            Section { header.compactRow() }
            if !model.ranges.isEmpty {
                Section {
                    HStack(alignment: .top, spacing: 20) {
                        ForEach(model.ranges) { RangeRow(range: $0, currency: model.currency) }
                    }
                    .padding(.vertical, 6)
                    .compactRow()
                }
            }
            ForEach(model.figureGroups) { group in
                Section {
                    FigureGrid(figures: group.figures.map { ($0.label, $0.value) }).compactRow()
                } header: {
                    CompactHeader(title: group.title)
                }
            }
            if let about = model.data?.text("description") {
                Section { ExpandableText(text: about).compactRow() } header: { CompactHeader(title: "About the company") }
            }
            Section {
                FlowLayout(spacing: 8) {
                    ForEach(model.researchLinks) { link in
                        Link(link.name, destination: link.url).buttonStyle(.compact)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .compactRow()
            } header: {
                CompactHeader(title: "Research")
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.name).font(.headline).lineLimit(2)
                    let classification = [model.data?.text("sector"), model.data?.text("industry")].compactMap { $0 }
                    if !classification.isEmpty {
                        Text(classification.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                price
            }
            Text(watchlistText).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
            if let error = model.addError {
                Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.negative)
            }
            FlowLayout(spacing: 8) {
                addMenu
                if environment.switches.isOn("portfolio") {
                    Button { addToPortfolio() } label: { Label("Portfolio", systemImage: "plus") }
                        .buttonStyle(.compact)
                        .accessibilityLabel("Add to portfolio")
                }
                Button("AI analysis", systemImage: "sparkles") { showsAnalysis = true }.buttonStyle(.compact)
            }
            // Without this, a list on iOS 27 stretches the buttons to the height of the row.
            .fixedSize(horizontal: false, vertical: true)
            if addedToPortfolio {
                Label("Added to your portfolio.", systemImage: "checkmark.circle").font(.caption).foregroundStyle(Theme.positive)
            }
        }
        .padding(.top, 6)
    }

    @ViewBuilder private var price: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if let price = model.data?.number("price") {
                Text(PriceFormat.price(price, currency: model.currency)).font(.title2.bold())
                if let change = model.data?.number("changePercentage") {
                    Text("\(change < 0 ? "▼" : "▲") \(PriceFormat.percent(change))").font(.subheadline.weight(.semibold))
                        .foregroundStyle(change < 0 ? Theme.negative : Theme.positive)
                }
                if let asOf = model.data?.priceAsOf {
                    Text(asOf.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(Theme.muted)
                        .accessibilityLabel("As of \(asOf.formatted(date: .abbreviated, time: .shortened))")
                }
            } else {
                Text(model.isRefreshing ? "Fetching the price…" : "No price saved").font(.caption).foregroundStyle(Theme.muted)
            }
        }
        .monospacedDigit().lineLimit(1).layoutPriority(1)
    }

    @ViewBuilder private var addMenu: some View {
        if let lists = model.lists, !lists.isEmpty {
            Menu {
                ForEach(lists) { list in
                    Button(list.holds(model.stock.symbol) ? "\(list.name) (already there)" : list.name) {
                        Task { await model.add(to: list) }
                    }
                    .disabled(list.holds(model.stock.symbol))
                }
            } label: {
                Label("Watchlist", systemImage: "plus")
            }
            .buttonStyle(.compact)
            .accessibilityLabel("Add to watchlist")
            .disabled(model.isAdding)
        }
    }

    private var watchlistText: String {
        guard let names = model.watchlistNames else { return "Your watchlists could not be checked." }
        return names.isEmpty ? "Not in your watchlists." : "In your watchlists: " + names.joined(separator: ", ")
    }
}

private struct RangeRow: View {
    let range: PriceRange
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(range.label).foregroundStyle(Theme.muted)
            ProgressView(value: range.percent, total: 100).tint(Theme.primary)
            HStack {
                Text(PriceFormat.price(range.low, currency: currency))
                Spacer(minLength: 4)
                Text(PriceFormat.price(range.high, currency: currency))
            }
            .monospacedDigit()
        }
        .font(.caption).lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(range.label): price is \(Int(range.percent)) percent of the way from "
                            + "\(PriceFormat.price(range.low, currency: currency)) to \(PriceFormat.price(range.high, currency: currency))")
    }
}

#Preview {
    NavigationStack { StockScreen(stock: StockRef(market: .us, symbol: "AAA", name: "Alpha Corp")) }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

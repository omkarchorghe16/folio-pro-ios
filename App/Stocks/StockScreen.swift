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
            Section { header.listRowBackground(Theme.panel) }
            if !model.ranges.isEmpty {
                Section("Where the price sits") {
                    ForEach(model.ranges) { RangeRow(range: $0, currency: model.currency).listRowBackground(Theme.panel) }
                }
            }
            ForEach(model.figureGroups) { group in
                Section(group.title) {
                    ForEach(group.figures) { figure in
                        LabeledContent(figure.label) { Text(figure.value).monospacedDigit() }.listRowBackground(Theme.panel)
                    }
                }
            }
            Section {
                NavigationLink {
                    AnalysisScreen(subject: model.analysisSubject)
                } label: {
                    Label("AI analysis", systemImage: "sparkles")
                }
                .listRowBackground(Theme.panel)
            }
            if let about = model.data?.text("description") {
                Section("About the company") { Text(about).listRowBackground(Theme.panel) }
            }
            Section("Research") {
                ForEach(model.researchLinks) { link in
                    Link(destination: link.url) { Label(link.name, systemImage: "arrow.up.right.square") }
                        .listRowBackground(Theme.panel)
                }
            }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.name).font(.title2.bold())
            let classification = [model.data?.text("sector"), model.data?.text("industry")].compactMap { $0 }
            if !classification.isEmpty {
                Text(classification.joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.muted)
            }
            if let price = model.data?.number("price") {
                HStack(alignment: .firstTextBaseline) {
                    Text(PriceFormat.price(price, currency: model.currency)).font(.largeTitle.bold())
                    if let change = model.data?.number("changePercentage") {
                        Text("\(change < 0 ? "▼" : "▲") \(PriceFormat.percent(change))")
                            .foregroundStyle(change < 0 ? Theme.negative : Theme.positive)
                    }
                }
                .monospacedDigit()
                if let asOf = model.data?.priceAsOf {
                    Text("As of \(asOf.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
            } else {
                Text(model.isRefreshing ? "Fetching the price…" : "No price is saved for this stock.")
                    .foregroundStyle(Theme.muted)
            }
            Text(watchlistText).font(.caption).foregroundStyle(Theme.muted)
            if let error = model.addError {
                Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.negative)
            }
            FlowLayout(spacing: 8) {
                addMenu
                if environment.switches.isOn("portfolio") {
                    Button("Add to portfolio", systemImage: "chart.pie") { addToPortfolio() }.buttonStyle(.bordered)
                }
            }
            // Without these, a list on iOS 27 drops the text and stretches the buttons to the height of the row.
            .labelStyle(.titleAndIcon)
            .fixedSize(horizontal: false, vertical: true)
            if addedToPortfolio {
                Label("Added to your portfolio.", systemImage: "checkmark.circle").font(.caption).foregroundStyle(Theme.positive)
            }
        }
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
                Label("Add to watchlist", systemImage: "plus")
            }
            .buttonStyle(.bordered)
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
            Text(range.label).font(.subheadline)
            ProgressView(value: range.percent, total: 100).tint(Theme.primary)
            HStack {
                Text("Low \(PriceFormat.price(range.low, currency: currency))")
                Spacer()
                Text("High \(PriceFormat.price(range.high, currency: currency))")
            }
            .font(.caption).monospacedDigit().foregroundStyle(Theme.muted)
        }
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

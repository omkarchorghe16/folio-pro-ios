import FolioKit
import SwiftUI

/// ETFs of the US or India: an overview of saved data, and the types with favorite ETFs and types first.
struct EtfScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeEtfCatalogService(), let marketData = environment.makeMarketDataService(),
           let overview = environment.makeOverviewService() {
            EtfContent(service: service, marketData: marketData, overview: overview).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct EtfContent: View {
    @State private var model: EtfViewModel
    @State private var opened: Int?
    @State private var analysis: AnalysisSubject?
    @State private var importing: CsvImportViewModel?
    @State private var overview: OverviewModel
    @State private var part = OverviewPart.overview
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any EtfCatalogServicing, marketData: any MarketDataServicing, overview: any OverviewServicing) {
        _overview = State(initialValue: OverviewModel(area: .etfs, service: overview))
        _model = State(initialValue: EtfViewModel(service: service, marketData: marketData))
    }

    var body: some View {
        content
        .background(Theme.background)
        .navigationTitle("ETFs")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(environment.switches.markets(for: "etfs", of: WatchlistMarket.self),
                      selection: Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } }), title: \.title)
        .reorderMode(isAvailable: part == .all && model.canReorderTypes && !model.catalog.categories.isEmpty)
        .toolbar {
            // Only the admin account may change the shared ETF types.
            if environment.session.isAdmin || environment.settings.useDemoData {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Import ETF types", systemImage: "square.and.arrow.down") {
                        if let service = environment.makeImportService() {
                            importing = CsvImportViewModel(kind: .etfTypes, market: model.market, service: service)
                        }
                    }
                }
            }
        }
        .popup(item: $importing, size: .small) { CsvImportPopup(model: $0) { Task { await model.load() } } }
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Type or ticker")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationDestination(item: $opened) { EtfTypeScreen(model: model, typeID: $0) }
        .navigationDestination(item: $analysis) { AnalysisScreen(subject: $0, related: model.related(to: $0)) }
        .task { if model.state == .idle { await model.load() } }
        .task(id: pricedSymbols) { await loadOverview() }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading:
            ProgressView("Loading ETFs…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message) where model.catalog.categories.isEmpty:
            ContentUnavailableView {
                Label("ETFs unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.prominentButton()
            }
        default:
            list
        }
    }

    /// The tickers the overview prices, with their market; a change (the list was loaded, another market) loads it again.
    private var pricedSymbols: [String] { [model.market.rawValue, model.state == .loaded ? "loaded" : ""] + model.catalog.etfs.map(\.symbol).sorted() }

    private func loadOverview() async {
        guard model.state == .loaded else { return }
        await overview.load(market: model.market, symbols: model.catalog.etfs.map(\.symbol))
    }

    private var list: some View {
        List {
            OverviewPicker(part: $part)
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
            // A search looks through the whole list.
            if part == .overview && model.query.isEmpty {
                EtfOverview(model: model, overview: overview, openType: { opened = $0 }, open: { analysis = $0 })
            } else {
                allTypes
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable {
            await model.load()
            await loadOverview()
        }
    }

    @ViewBuilder private var allTypes: some View {
        if !model.favoriteEtfs.isEmpty {
            Section("Favorite ETFs") {
                ForEach(model.favoriteEtfs) { etf in
                    StarredRow(title: etf.symbol, detail: etf.name ?? "", isOn: true, open: { analysis = model.subject(of: etf) },
                               toggle: { Task { await model.toggleFavorite(etf: etf) } })
                }
            }
        }
        if !model.favoriteTypes.isEmpty {
            Section("Favorite types") { rows(model.favoriteTypes, favorites: true) }
        }
        if !model.otherTypes.isEmpty {
            Section("ETF types") { rows(model.otherTypes, favorites: false) }
        }
        if model.shownTypes.isEmpty && model.favoriteEtfs.isEmpty {
            Text(model.query.isEmpty ? "This market has no ETF types yet." : "Nothing matches.")
                .foregroundStyle(Theme.muted)
        }
    }

    private func rows(_ types: [EtfGroup], favorites: Bool) -> some View {
        ForEach(types) { type in
            let count = model.etfs(in: type).count
            StarredRow(title: type.name, detail: "\(count) \(count == 1 ? "ETF" : "ETFs")", isOn: type.favorite,
                       open: { opened = type.id }, toggle: { Task { await model.toggleFavorite(type: type) } })
        }
        .onMove(perform: model.canReorderTypes ? { source, destination in
            Task { await model.moveTypes(favorites: favorites, from: source, to: destination) }
        } : nil)
    }
}

/// The ETFs of one type with prices, and the type's AI analysis.
private struct EtfTypeScreen: View {
    let model: EtfViewModel
    let typeID: Int
    @State private var opened: AnalysisSubject?
    @State private var saving: SaveRequest?
    @State private var sort = EtfSort.own
    @AppStorage("folio.watchlistFigure") private var figureLabel = ""

    var body: some View {
        List {
            if let type = model.type(typeID) {
                Section {
                    ForEach(sort.arrange(model.etfs(in: type), quotes: model.quotes)) { etf in
                        HStack(spacing: 4) {
                            let stock = StockRef(market: model.market, symbol: etf.symbol, name: etf.name ?? etf.symbol)
                            let figures = RowFigure.day(model.quotes[etf.symbol])
                            let figure = RowFigure.shown(figureLabel, in: figures)
                            WatchlistRow(item: WatchlistItem(id: etf.id, symbol: etf.symbol, name: stock.name),
                                         quote: model.quotes[etf.symbol], currency: model.market == .us ? "USD" : "INR",
                                         isLoading: model.isUpdatingPrices, figure: figure) {
                                opened = .etf(stock, types: model.typeNames(of: etf))
                            } nextFigure: {
                                figureLabel = RowFigure.next(after: figure?.label ?? "", in: figures)
                            }
                            StarButton(isOn: etf.favorite, name: etf.symbol) { Task { await model.toggleFavorite(etf: etf) } }
                        }
                        .compactRow()
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Add to a watchlist", systemImage: "plus") {
                                saving = SaveRequest(stock: StockRef(market: model.market, symbol: etf.symbol, name: etf.name ?? etf.symbol))
                            }
                            .tint(Theme.primary)
                        }
                    }
                    .onMove(perform: sort == .own ? { source, destination in
                        Task { await model.moveEtfs(in: type, from: source, to: destination) }
                    } : nil)
                    if type.etfIds.isEmpty {
                        Text("No ETF here yet.").foregroundStyle(Theme.muted)
                    }
                } footer: {
                    if let message = model.message { Text(message) }
                }
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .toolbar {
            if let type = model.type(typeID) {
                ToolbarItem(placement: .topBarTrailing) { SortMenu(selection: $sort, choices: EtfSort.allCases, title: \.rawValue) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("AI analysis of this type", systemImage: "sparkles") {
                        opened = model.subject(of: type)
                    }
                }
            }
        }
        .reorderMode(isAvailable: sort == .own && (model.type(typeID)?.etfIds.count ?? 0) > 1)
        .navigationTitle(model.type(typeID)?.name ?? "ETF type")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { AnalysisScreen(subject: $0, related: model.related(to: $0)) }
        .saveToWatchlistPopup($saving)
        .task { if let type = model.type(typeID) { await model.loadPrices(of: type) } }
    }
}

#Preview {
    NavigationStack { EtfScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

import FolioKit
import SwiftUI

/// US and India watchlists: first the names of your lists (drag to reorder, star a favorite), then a list opens to its stocks
/// (favorites first) with prices, where you add, remove and star them.
struct WatchlistsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            if let service = environment.makeWatchlistsService(), let marketData = environment.makeMarketDataService() {
                WatchlistsContent(service: service, marketData: marketData, columns: environment.makeColumnPreferencesService())
                    .id(environment.revision)
            } else {
                ContentUnavailableView {
                    Label("No backend address", systemImage: "network.slash")
                } description: {
                    Text("Set the address of the backend under More, Environment, or switch on demo data.")
                }
                .navigationTitle("Watchlists")
            }
        }
    }
}

private struct WatchlistsContent: View {
    @State private var model: WatchlistsViewModel
    @State private var importing: CsvImportViewModel?
    @State private var choosingColumns: ColumnChooserViewModel?
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any WatchlistsServicing, marketData: any MarketDataServicing, columns: (any ColumnPreferencesServicing)?) {
        _model = State(initialValue: WatchlistsViewModel(service: service, marketData: marketData, columns: columns))
    }

    var body: some View {
        content
        .background(Theme.background)
        .navigationTitle("Watchlists")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(environment.switches.watchlistMarkets(), selection: marketBinding, title: \.title, replacesTitle: true)
        .reorderMode(isAvailable: model.lists.count > 1)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Import from a CSV file", systemImage: "square.and.arrow.down") { openImport() }
                    Button("Choose columns", systemImage: "tablecells") { openColumns() }
                }
            }
        }
        .popup(item: $importing, size: .small) { CsvImportPopup(model: $0) { Task { await model.load() } } }
        .popup(item: $choosingColumns, onDismiss: { Task { await model.loadColumns() } }) { ColumnChooserPopup(model: $0) }
        .onAppear { Task { await model.load() } }
        .navigationDestination(for: WatchlistRoute.self) { WatchlistStocksScreen(model: model, listID: $0.id) }
        .navigationDestination(for: StockRef.self) { StockScreen(stock: $0) }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading where model.lists.isEmpty:
            ProgressView("Loading watchlists…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message) where model.lists.isEmpty:
            ContentUnavailableView {
                Label("Watchlists unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
            }
        case .loaded where model.isEmpty:
            ContentUnavailableView("No watchlists", systemImage: "tray", description: Text("This market has no watchlists yet."))
        default:
            lists
        }
    }

    /// The names of the lists, in your own order (favorites first on the web too). A list opens to its stocks.
    private var lists: some View {
        List {
            if let message = model.actionMessage {
                Text(message).font(.footnote).foregroundStyle(Theme.negative)
            }
            ForEach(model.lists) { list in
                HStack(spacing: Theme.spacing) {
                    NavigationLink(value: WatchlistRoute(id: list.id)) {
                        HStack {
                            Text(list.name).font(.subheadline.weight(.semibold))
                            Spacer(minLength: 8)
                            Text("\(list.items.count)").font(.footnote).foregroundStyle(Theme.muted).monospacedDigit()
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(list.name), \(list.items.count) \(list.items.count == 1 ? "stock" : "stocks")")
                    .accessibilityHint("Opens the stocks")
                    Button {
                        Task { await model.toggleFavorite(list: list) }
                    } label: {
                        Image(systemName: list.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(list.isFavorite ? Theme.accent : Theme.muted)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(list.isFavorite ? "Remove \(list.name) from favorites" : "Add \(list.name) to favorites")
                }
                .compactRow()
            }
            .onMove { source, destination in Task { await model.moveLists(from: source, to: destination) } }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable { await model.load() }
    }

    private func openImport() {
        guard let service = environment.makeImportService() else { return }
        importing = CsvImportViewModel(kind: .watchlists, market: model.market, service: service)
    }

    private func openColumns() {
        guard let service = environment.makeColumnPreferencesService() else { return }
        choosingColumns = ColumnChooserViewModel(service: service)
    }

    private var marketBinding: Binding<WatchlistMarket> {
        Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } })
    }
}

/// The stocks of one list (favorites first) with prices: add, remove and star them, or star the list.
private struct WatchlistRoute: Hashable { let id: Int }

private struct WatchlistStocksScreen: View {
    let model: WatchlistsViewModel
    /// The list shown; the menu of the title changes it.
    @State private var listID: Int
    @State private var opened: StockRef?
    @AppStorage("folio.watchlistFigure") private var figureLabel = ""
    @State private var adding: AddStockViewModel?
    @State private var removes: WatchlistItem?
    @State private var showsTable = false
    @Environment(AppEnvironmentModel.self) private var environment

    init(model: WatchlistsViewModel, listID: Int) {
        self.model = model
        _listID = State(initialValue: listID)
    }

    private var list: Watchlist? { model.lists.first { $0.id == listID } }

    var body: some View {
        Group {
            if let list {
                if showsTable { WatchlistTableView(model: model, list: list) } else { stocks(of: list) }
            } else {
                ContentUnavailableView("This list is gone", systemImage: "tray")
            }
        }
        .background(Theme.background)
        .navigationTitle(list?.name ?? "Watchlist")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let list {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add stock", systemImage: "plus") { openAdd(list) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("List options", systemImage: "ellipsis.circle") {
                        Button(showsTable ? "Show as a list" : "Show as a table", systemImage: showsTable ? "list.bullet" : "tablecells") {
                            showsTable.toggle()
                        }
                        Button(list.isFavorite ? "Remove list from favorites" : "Make list a favorite",
                               systemImage: list.isFavorite ? "star.slash" : "star") { Task { await model.toggleFavorite(list: list) } }
                    }
                }
            }
        }
        .toolbarTitleMenu {
            if model.lists.count > 1 {
                Picker("Watchlist", selection: $listID) { ForEach(model.lists) { Text($0.name).tag($0.id) } }
            }
        }
        .navigationDestination(item: $opened) { StockScreen(stock: $0) }
        .onChange(of: listID) { if let list { model.select(list: list) } }
        .onAppear {
            if let list { model.select(list: list) }
            Task { await model.load() }
        }
        .popup(item: $adding, onDismiss: { Task { await model.load() } }) { AddStockSheet(model: $0) }
        .confirmPopup("Remove \(removes?.symbol ?? "this stock")?", isPresented: Binding(
            get: { removes != nil }, set: { if !$0 { removes = nil } }), confirmTitle: "Remove from \(list?.name ?? "list")",
            role: .destructive) {
            if let list, let item = removes { Task { await model.remove(item, from: list) } }
        }
    }

    private func openAdd(_ list: Watchlist) {
        guard let symbols = environment.makeSymbolSearchService() else { return }
        adding = AddStockViewModel(list: list, symbols: symbols, service: model.service)
    }

    private func stocks(of list: Watchlist) -> some View {
        List {
            Section {
                if list.items.isEmpty {
                    Text("No stocks in this list yet. Use + to add one.").foregroundStyle(Theme.muted).compactRow()
                }
                ForEach(list.sortedItems) { item in
                    let figures = model.figures(for: item)
                    let figure = RowFigure.shown(figureLabel, in: figures)
                    WatchlistRow(item: item, quote: model.quote(for: item), currency: list.currency, isLoading: model.isUpdatingPrices,
                                 figure: figure, showsRange: model.tableColumns.contains { $0.key == WeekRange.columnKey }) {
                        opened = StockRef(market: list.market, symbol: WatchlistSymbol.normalized(item.symbol, market: list.market),
                                          name: item.name)
                    } nextFigure: {
                        figureLabel = RowFigure.next(after: figure?.label ?? "", in: figures)
                    }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Remove", systemImage: "trash") { removes = item }
                            .tint(Theme.negative)
                        Button(item.isFavorite ? "Unstar" : "Star", systemImage: item.isFavorite ? "star.slash" : "star") {
                            Task { await model.toggleFavorite(item) }
                        }
                        .tint(Theme.primary)
                    }
                    .compactRow()
                }
            } header: {
                CompactHeader(title: "\(list.items.count) \(list.items.count == 1 ? "stock" : "stocks") · \(list.currency)",
                              detail: list.items.first.flatMap { RowFigure.shown(figureLabel, in: model.figures(for: $0))?.label })
            } footer: {
                if model.priceError != nil || model.actionMessage != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        if let error = model.priceError {
                            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                        }
                        if let message = model.actionMessage { Text(message) }
                    }
                }
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable { await model.load() }
    }
}

#Preview {
    WatchlistsScreen().environment(AppEnvironmentModel(store: DemoSettingsStore())).preferredColorScheme(.dark)
}

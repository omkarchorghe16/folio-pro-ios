import FolioKit
import SwiftUI

/// US and India watchlists: pick a list, see its stocks (favorites first) with prices, add,
/// remove and star them.
struct WatchlistsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            if let service = environment.makeWatchlistsService(), let marketData = environment.makeMarketDataService() {
                WatchlistsContent(service: service, marketData: marketData)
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
    @State private var adding: AddStockViewModel?
    @State private var removes: WatchlistItem?
    @State private var reordersLists = false
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any WatchlistsServicing, marketData: any MarketDataServicing) {
        _model = State(initialValue: WatchlistsViewModel(service: service, marketData: marketData))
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
        .navigationTitle("Watchlists")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let list = model.selected {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add stock", systemImage: "plus") { openAdd(list) }
                }
            }
            if model.lists.count > 1 {
                ToolbarItem(placement: .topBarTrailing) { listMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reorder lists", systemImage: "arrow.up.arrow.down") { reordersLists = true }
                }
            }
            ToolbarItem(placement: .topBarLeading) { favoriteButton }
        }
        // Also after the stock page, which can add to a list.
        .onAppear { Task { await model.load() } }
        .navigationDestination(for: StockRef.self) { StockScreen(stock: $0) }
        .popup(item: $adding, onDismiss: { Task { await model.load() } }) { AddStockSheet(model: $0) }
        .popup(isPresented: $reordersLists) { ReorderListsPopup(model: model) }
        .confirmationDialog("Remove \(removes?.symbol ?? "this stock")?", isPresented: Binding(
            get: { removes != nil }, set: { if !$0 { removes = nil } }), titleVisibility: .visible, presenting: removes) { item in
            Button("Remove from \(model.selected?.name ?? "list")", role: .destructive) {
                if let list = model.selected { Task { await model.remove(item, from: list) } }
            }
        }
    }

    private func openAdd(_ list: Watchlist) {
        guard let symbols = environment.makeSymbolSearchService() else { return }
        adding = AddStockViewModel(list: list, symbols: symbols, service: model.service)
    }

    @ViewBuilder private var favoriteButton: some View {
        if let list = model.selected {
            Button(list.isFavorite ? "Remove list from favorites" : "Make list a favorite",
                   systemImage: list.isFavorite ? "star.fill" : "star") { Task { await model.toggleFavorite(list: list) } }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading:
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
            if let list = model.selected { stocks(of: list) }
        }
    }

    private func stocks(of list: Watchlist) -> some View {
        List {
            Section {
                ForEach(list.sortedItems) { item in
                    NavigationLink(value: StockRef(market: list.market,
                                                   symbol: WatchlistSymbol.normalized(item.symbol, market: list.market),
                                                   name: item.name)) {
                        WatchlistRow(item: item, quote: model.quote(for: item), currency: list.currency,
                                     isLoading: model.isUpdatingPrices)
                    }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Remove", systemImage: "trash") { removes = item }
                            .tint(Theme.negative)
                        Button(item.isFavorite ? "Unstar" : "Star", systemImage: item.isFavorite ? "star.slash" : "star") {
                            Task { await model.toggleFavorite(item) }
                        }
                        .tint(Theme.primary)
                    }
                    .listRowBackground(Theme.panel)
                }
            } header: {
                Text("\(list.name) · \(list.items.count) stocks · \(list.currency)")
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

    private var listMenu: some View {
        Menu {
            ForEach(model.lists) { list in
                Button {
                    model.select(list: list)
                } label: {
                    Label(list.name, systemImage: list.id == model.selected?.id ? "checkmark" : (list.isFavorite ? "star.fill" : "list.bullet"))
                }
            }
        } label: {
            Label("Choose watchlist", systemImage: "list.bullet")
        }
    }

    private var marketBinding: Binding<WatchlistMarket> {
        Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } })
    }
}

/// Drag the lists into your own order; each move is saved at once. The same order is used on the web.
private struct ReorderListsPopup: View {
    let model: WatchlistsViewModel
    @Environment(\.dismiss) private var systemDismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.lists) { list in
                    HStack {
                        Text(list.name)
                        if list.isFavorite { Image(systemName: "star.fill").foregroundStyle(Theme.accent).accessibilityLabel("Favorite") }
                        Spacer()
                        Text("\(list.items.count)").foregroundStyle(Theme.muted)
                    }
                    .listRowBackground(Theme.panel)
                }
                .onMove { source, destination in Task { await model.moveLists(from: source, to: destination) } }
                if let message = model.actionMessage {
                    Text(message).foregroundStyle(Theme.negative).listRowBackground(Theme.panel)
                }
            }
            .environment(\.editMode, .constant(.active))
            .themedScroll()
            .navigationTitle("Order of \(model.market.title) lists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismissPopup(systemDismiss) } } }
        }
    }
}

#Preview {
    WatchlistsScreen().environment(AppEnvironmentModel(store: DemoSettingsStore())).preferredColorScheme(.dark)
}

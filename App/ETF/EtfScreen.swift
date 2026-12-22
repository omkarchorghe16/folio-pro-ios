import FolioKit
import SwiftUI

/// ETFs of the US or India by type, favorite types first.
struct EtfScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeEtfCatalogService(), let marketData = environment.makeMarketDataService() {
            EtfContent(service: service, marketData: marketData).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct EtfContent: View {
    @State private var model: EtfViewModel
    @State private var opened: Int?
    @State private var importing: CsvImportViewModel?
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any EtfCatalogServicing, marketData: any MarketDataServicing) {
        _model = State(initialValue: EtfViewModel(service: service, marketData: marketData))
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Market", selection: Binding(get: { model.market }, set: { market in
                Task { await model.select(market: market) }
            })) {
                ForEach(WatchlistMarket.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .top])
            .padding(.bottom, 8)

            content
        }
        .background(Theme.background)
        .navigationTitle("ETFs")
        .navigationBarTitleDisplayMode(.inline)
        .reorderMode(isAvailable: model.canReorderTypes && !model.catalog.categories.isEmpty)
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
        .task { if model.state == .idle { await model.load() } }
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
                Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
            }
        default:
            list
        }
    }

    private var list: some View {
        List {
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
            if !model.favoriteTypes.isEmpty {
                Section("Favorite types") { rows(model.favoriteTypes, favorites: true) }
            }
            if !model.otherTypes.isEmpty {
                Section("ETF types") { rows(model.otherTypes, favorites: false) }
            }
            if model.shownTypes.isEmpty {
                Text(model.query.isEmpty ? "This market has no ETF types yet." : "Nothing matches.")
                    .foregroundStyle(Theme.muted)
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable { await model.load() }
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

    var body: some View {
        List {
            if let type = model.type(typeID) {
                Section {
                    Button {
                        opened = .etfType(name: type.name, market: model.market, symbols: model.etfs(in: type).map(\.symbol))
                    } label: {
                        Label("AI analysis of this type", systemImage: "sparkles")
                    }
                    .listRowBackground(Theme.panel)
                }
                Section {
                    ForEach(model.etfs(in: type)) { etf in
                        HStack {
                            Button {
                                opened = .etf(StockRef(market: model.market, symbol: etf.symbol, name: etf.name ?? etf.symbol),
                                              types: model.typeNames(of: etf))
                            } label: {
                                WatchlistRow(item: WatchlistItem(id: etf.id, symbol: etf.symbol, name: etf.name ?? etf.symbol),
                                             quote: model.quotes[etf.symbol],
                                             currency: model.market == .us ? "USD" : "INR", isLoading: model.isUpdatingPrices)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            let stock = StockRef(market: model.market, symbol: etf.symbol, name: etf.name ?? etf.symbol)
                            AddToWatchlistButton(stock: stock) { saving = SaveRequest(stock: stock) }
                            StarButton(isOn: etf.favorite, name: etf.symbol) { Task { await model.toggleFavorite(etf: etf) } }
                        }
                        .listRowBackground(Theme.panel)
                    }
                    .onMove { source, destination in Task { await model.moveEtfs(in: type, from: source, to: destination) } }
                    if type.etfIds.isEmpty {
                        Text("No ETF here yet.").foregroundStyle(Theme.muted)
                    }
                } footer: {
                    if let message = model.message { Text(message) }
                }
            }
        }
        .themedScroll()
        .reorderMode(isAvailable: (model.type(typeID)?.etfIds.count ?? 0) > 1)
        .navigationTitle(model.type(typeID)?.name ?? "ETF type")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { AnalysisScreen(subject: $0) }
        .saveToWatchlistPopup($saving)
        .task { if let type = model.type(typeID) { await model.loadPrices(of: type) } }
    }
}

#Preview {
    NavigationStack { EtfScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

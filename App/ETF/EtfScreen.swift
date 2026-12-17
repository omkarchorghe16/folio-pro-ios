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
                Section("Favorite types") { rows(model.favoriteTypes) }
            }
            if !model.otherTypes.isEmpty {
                Section("ETF types") { rows(model.otherTypes) }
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

    private func rows(_ types: [EtfGroup]) -> some View {
        ForEach(types) { type in
            HStack {
                Button { opened = type.id } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(type.name).font(.headline)
                        let count = model.etfs(in: type).count
                        Text("\(count) \(count == 1 ? "ETF" : "ETFs")").font(.caption).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                StarButton(isOn: type.favorite, name: type.name) { Task { await model.toggleFavorite(type: type) } }
            }
            .listRowBackground(Theme.panel)
        }
    }
}

/// The ETFs of one type with prices, and the type's AI analysis.
private struct EtfTypeScreen: View {
    let model: EtfViewModel
    let typeID: Int
    @State private var opened: AnalysisSubject?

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
                            StarButton(isOn: etf.favorite, name: etf.symbol) { Task { await model.toggleFavorite(etf: etf) } }
                        }
                        .listRowBackground(Theme.panel)
                    }
                    if type.etfIds.isEmpty {
                        Text("No ETF here yet.").foregroundStyle(Theme.muted)
                    }
                } footer: {
                    if let message = model.message { Text(message) }
                }
            }
        }
        .themedScroll()
        .navigationTitle(model.type(typeID)?.name ?? "ETF type")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { AnalysisScreen(subject: $0) }
        .task { if let type = model.type(typeID) { await model.loadPrices(of: type) } }
    }
}

private struct StarButton: View {
    let isOn: Bool
    let name: String
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: isOn ? "star.fill" : "star")
                .foregroundStyle(isOn ? Theme.accent : Theme.muted)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Remove \(name) from favorites" : "Add \(name) to favorites")
    }
}

#Preview {
    NavigationStack { EtfScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

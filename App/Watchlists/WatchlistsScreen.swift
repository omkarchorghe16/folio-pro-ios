import FolioKit
import SwiftUI

/// US and India watchlists: pick a list, see its stocks (favorites first). Prices and editing come next.
struct WatchlistsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            if let service = environment.makeWatchlistsService() {
                WatchlistsContent(service: service)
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

    init(service: any WatchlistsServicing) {
        _model = State(initialValue: WatchlistsViewModel(service: service))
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
            if model.lists.count > 1 {
                ToolbarItem(placement: .topBarTrailing) { listMenu }
            }
        }
        .task { if model.state == .idle { await model.load() } }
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
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.symbol).font(.headline)
                            if item.name != item.symbol {
                                Text(item.name).font(.subheadline).foregroundStyle(Theme.muted)
                            }
                        }
                        Spacer()
                        if item.isFavorite {
                            Image(systemName: "star.fill").foregroundStyle(Theme.accent).accessibilityLabel("Favorite")
                        }
                    }
                    .listRowBackground(Theme.panel)
                }
            } header: {
                Text("\(list.name) · \(list.items.count) stocks · \(list.currency)")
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

#Preview {
    WatchlistsScreen().environment(AppEnvironmentModel(store: DemoSettingsStore())).preferredColorScheme(.dark)
}

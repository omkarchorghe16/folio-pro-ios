import FolioKit
import SwiftUI

/// The user's groups of coins, favorite coins and groups first; a coin or group opens its AI analysis.
struct CryptoScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeCryptoCatalogService() {
            CryptoContent(service: service).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct CryptoContent: View {
    @State private var model: CryptoViewModel
    @State private var opened: Int?
    @State private var analysis: AnalysisSubject?

    @State private var form: CryptoFormModel?

    init(service: any CryptoCatalogServicing) {
        _model = State(initialValue: CryptoViewModel(service: service))
    }

    var body: some View {
        content
            .background(Theme.background)
            .navigationTitle("Crypto")
            .navigationBarTitleDisplayMode(.inline)
            .reorderMode(isAvailable: model.canReorderGroups && !model.catalog.categories.isEmpty)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Add", systemImage: "plus") {
                        Button("Add a group") { form = CryptoFormModel(kind: .group, service: model.service) }
                        Button("Add a coin") { form = CryptoFormModel(kind: .coin, groups: model.catalog.categories, service: model.service) }
                            .disabled(model.catalog.categories.isEmpty)
                    }
                }
            }
            .popup(item: $form) { CryptoFormPopup(model: $0) { await model.load() } }
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Group or coin")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationDestination(item: $opened) { CryptoGroupScreen(model: model, groupID: $0) }
            .navigationDestination(item: $analysis) { AnalysisScreen(subject: $0) }
            .task { if model.state == .idle { await model.load() } }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading:
            ProgressView("Loading coins…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message) where model.catalog.categories.isEmpty:
            ContentUnavailableView {
                Label("Crypto unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.prominentButton()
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
            if !model.favoriteCoins.isEmpty {
                Section("Favorite coins") {
                    ForEach(model.favoriteCoins) { coin in
                        StarredRow(title: coin.symbol, detail: coin.title, isOn: true,
                                   open: { analysis = .coin(name: coin.title, symbol: coin.symbol) },
                                   toggle: { Task { await model.toggleFavorite(coin: coin) } })
                    }
                }
            }
            if !model.favoriteGroups.isEmpty {
                Section("Favorite groups") { rows(model.favoriteGroups, favorites: true) }
            }
            if !model.otherGroups.isEmpty {
                Section("Groups") { rows(model.otherGroups, favorites: false) }
            }
            if model.shownGroups.isEmpty && model.favoriteCoins.isEmpty {
                Text(model.query.isEmpty ? "You have no groups of coins yet." : "Nothing matches.")
                    .foregroundStyle(Theme.muted)
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable { await model.load() }
    }

    private func rows(_ groups: [CryptoGroup], favorites: Bool) -> some View {
        ForEach(groups) { group in
            let count = model.coins(in: group).count
            StarredRow(title: group.name, detail: "\(count) \(count == 1 ? "coin" : "coins")", isOn: group.favorite,
                       open: { opened = group.id }, toggle: { Task { await model.toggleFavorite(group: group) } })
        }
        .onMove(perform: model.canReorderGroups ? { source, destination in
            Task { await model.moveGroups(favorites: favorites, from: source, to: destination) }
        } : nil)
    }
}

private struct CryptoGroupScreen: View {
    let model: CryptoViewModel
    let groupID: Int
    @State private var opened: AnalysisSubject?
    @State private var form: CryptoFormModel?

    var body: some View {
        List {
            if let group = model.group(groupID) {
                Section {
                    ForEach(model.coins(in: group)) { coin in
                        StarredRow(title: coin.symbol, detail: coin.title, isOn: coin.favorite,
                                   open: { opened = .coin(name: coin.title, symbol: coin.symbol) },
                                   toggle: { Task { await model.toggleFavorite(coin: coin) } })
                    }
                    .onMove { source, destination in Task { await model.moveCoins(in: group, from: source, to: destination) } }
                    if group.coinIds.isEmpty {
                        Text("No coin here yet.").foregroundStyle(Theme.muted)
                    }
                } footer: {
                    if let message = model.message { Text(message) }
                }
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .toolbar {
            if let group = model.group(groupID) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add a coin", systemImage: "plus") {
                        form = CryptoFormModel(kind: .coin, groups: model.catalog.categories, group: group.id, service: model.service)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("AI analysis of this group", systemImage: "sparkles") {
                        opened = .coinGroup(name: group.name, symbols: model.coins(in: group).map(\.symbol))
                    }
                }
            }
        }
        .popup(item: $form) { CryptoFormPopup(model: $0) { await model.load() } }
        .reorderMode(isAvailable: (model.group(groupID)?.coinIds.count ?? 0) > 1)
        .navigationTitle(model.group(groupID)?.name ?? "Group")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { AnalysisScreen(subject: $0) }
    }
}

#Preview {
    NavigationStack { CryptoScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

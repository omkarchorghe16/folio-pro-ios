import FolioKit
import SwiftUI

/// The US IPO calendar and the India IPO lists by status, favorites first.
struct IpoScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeIpoService() {
            IpoContent(service: service).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct IpoContent: View {
    @State private var model: IpoViewModel
    @State private var opened: IpoListing?
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any IpoServicing) {
        _model = State(initialValue: IpoViewModel(service: service))
    }

    var body: some View {
        list
        .background(Theme.background)
        .navigationTitle("IPO")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(environment.switches.markets(for: "ipo", of: WatchlistMarket.self),
                      selection: Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } }), title: \.title)
        .reorderMode(isAvailable: model.canReorder && model.hasLoaded)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Company or symbol")
        .autocorrectionDisabled()
        .navigationDestination(item: $opened) { IpoDetailScreen(model: model, ipo: $0) }
        .task { if !model.hasLoaded { await model.load() } }
    }

    private var list: some View {
        List {
            HStack(spacing: 8) {
                Picker("Status", selection: Binding(get: { model.status }, set: { model.select(status: $0) })) {
                    ForEach(IpoView.statuses(model.market)) { Text("\($0.label) (\(model.count($0.status)))").tag($0.status) }
                }
                if model.market == .india {
                    Picker("Issue", selection: $model.issue) {
                        ForEach(IssueFilter.allCases) { Text($0.title).tag($0) }
                    }
                }
                Spacer(minLength: 0)
                SortMenu(selection: $model.sort, choices: IpoSort.choices(model.market), title: \.rawValue)
            }
            .labelsHidden().pickerStyle(.menu).font(.subheadline)
            .frame(minHeight: 44)
            .compactRow()
            ForEach(model.failures, id: \.self) { failure in
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
            if !model.failures.isEmpty {
                Button("Retry") { Task { await model.load() } }
            }
            if let message = model.message {
                Text(message).foregroundStyle(Theme.negative)
            }
            if !model.favorites.isEmpty {
                Section("Favorites") { rows(model.favorites, favorites: true) }
            }
            if model.isLoading {
                ProgressView("Loading IPOs…").frame(maxWidth: .infinity)
            } else if model.others.isEmpty && model.favorites.isEmpty && model.failures.isEmpty {
                Text("No IPOs here.").foregroundStyle(Theme.muted)
            } else {
                rows(model.others, favorites: false)
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable { await model.load() }
    }

    private func rows(_ items: [IpoListing], favorites: Bool) -> some View {
        ForEach(items) { ipo in
            let price = IpoView.priceRange(ipo, market: model.market)
            let size = IpoView.size(ipo.offerSize, market: model.market)
            StarredRow(title: ipo.name,
                       detail: [IpoView.timing(ipo), price, size].filter { $0 != PriceFormat.missing }.joined(separator: " · "),
                       isOn: model.favoriteIDs.contains(ipo.id),
                       open: { opened = ipo }, toggle: { Task { await model.toggleFavorite(ipo) } })
        }
        .onMove(perform: model.canReorder ? { source, destination in
            Task { await model.move(favorites: favorites, from: source, to: destination) }
        } : nil)
    }
}

private struct IpoDetailScreen: View {
    let model: IpoViewModel
    let ipo: IpoListing
    @State private var detail: IpoDetail?
    @State private var error: String?
    @State private var analysis: AnalysisSubject?

    var body: some View {
        List {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ipo.name).font(.headline)
                        Text(IpoView.timing(ipo)).font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    Button("AI analysis", systemImage: "sparkles") {
                        analysis = .ipo(market: model.market, id: ipo.id, name: ipo.name)
                    }
                    .buttonStyle(.compact)
                }
                if let error {
                    Text(error).foregroundStyle(Theme.negative)
                    Button("Retry") { Task { await load() } }
                }
            }
            .compactRow()

            Section("Details") {
                ForEach(IpoView.facts(ipo, detail: detail, market: model.market)) { fact in
                    LabeledContent(fact.label) { Text(fact.value).monospacedDigit() }.font(.footnote).compactRow()
                }
            }
            let links = IpoView.links(detail)
            if !links.isEmpty {
                Section("Links") {
                    ForEach(links) { link in
                        Link(destination: link.url) { Label(link.name, systemImage: "arrow.up.right.square") }
                            .compactRow()
                    }
                }
            }
        }
        .themedScroll()
        .environment(\.defaultMinListRowHeight, 32)
        .navigationTitle(ipo.symbol ?? "IPO")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                StarButton(isOn: model.favoriteIDs.contains(ipo.id), name: ipo.name) { Task { await model.toggleFavorite(ipo) } }
            }
        }
        .task { if detail == nil { await load() } }
        .navigationDestination(item: $analysis) { AnalysisScreen(subject: $0) }
    }

    private func load() async {
        error = nil
        do {
            detail = try await model.service.detail(market: model.market, ipo: ipo)
        } catch is CancellationError {
            return
        } catch {
            self.error = "More details could not be loaded."
        }
    }
}

#Preview {
    NavigationStack { IpoScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

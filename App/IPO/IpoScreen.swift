import FolioKit
import SwiftUI

/// An overview of the IPOs that matter now, and the US IPO calendar and the India IPO lists by status, favorites first.
struct IpoScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeIpoService(), let overview = environment.makeOverviewService() {
            IpoContent(service: service, overview: overview).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct IpoContent: View {
    @State private var model: IpoViewModel
    @State private var opened: IpoListing?
    @State private var analysis: AnalysisSubject?
    @State private var overview: OverviewModel
    @State private var part = OverviewPart.overview
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any IpoServicing, overview: any OverviewServicing) {
        _overview = State(initialValue: OverviewModel(area: .ipos, service: overview))
        _model = State(initialValue: IpoViewModel(service: service))
    }

    var body: some View {
        list
        .background(Theme.background)
        .navigationTitle("IPO")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(environment.switches.markets(for: "ipo", of: WatchlistMarket.self),
                      selection: Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } }), title: \.title)
        .reorderMode(isAvailable: part == .all && model.canReorder && model.hasLoaded)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Company or symbol")
        .autocorrectionDisabled()
        .navigationDestination(item: $opened) { IpoDetailScreen(model: model, ipo: $0) }
        .navigationDestination(item: $analysis) { AnalysisScreen(subject: $0) }
        .task { if !model.hasLoaded { await model.load() } }
        .task(id: model.market) { await overview.load(market: model.market) }
    }

    private var list: some View {
        List {
            OverviewPicker(part: $part)
            ForEach(model.failures, id: \.self) { failure in
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
            if !model.failures.isEmpty {
                Button("Retry") { Task { await model.load() } }
            }
            if let message = model.message {
                Text(message).foregroundStyle(Theme.negative)
            }
            // A search looks through the lists.
            if part == .overview && model.query.isEmpty { summary } else { allIpos }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable {
            await model.load()
            await overview.load(market: model.market)
        }
    }

    /// Favorites, what is open, coming, biggest and done, and the newest analyses.
    @ViewBuilder private var summary: some View {
        if model.isLoading && !model.hasLoaded {
            ProgressView("Loading IPOs…").frame(maxWidth: .infinity).compactRow()
        }
        if !model.allFavorites.isEmpty {
            Section("Favorites") { summaryRows(model.allFavorites) }
        }
        ForEach(IpoView.cards(model.market, lists: model.lists)) { card in
            Section(card.heading) { summaryRows(card.ipos) }
        }
        LatestAnalysesSection(overview: overview, item: model.overview) { analysis = $0 }
    }

    private func summaryRows(_ ipos: [IpoListing]) -> some View {
        ForEach(ipos) { ipo in
            let price = IpoView.priceRange(ipo, market: model.market), size = IpoView.size(ipo.offerSize, market: model.market)
            OverviewRow(title: ipo.name,
                        detail: [IpoView.timing(ipo), price, ipo.issueType == "sme" ? "SME" : ""]
                            .filter { !$0.isEmpty && $0 != PriceFormat.missing }.joined(separator: " · "),
                        value: size == PriceFormat.missing ? "" : size) { opened = ipo }
        }
    }

    @ViewBuilder private var allIpos: some View {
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

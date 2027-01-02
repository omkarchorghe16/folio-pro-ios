import FolioKit
import SwiftUI

/// Sector research: an overview of saved analyses, and the US or India list with the user's favorites first. A sector opens its AI analyses.
struct SectorsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeSectorsService(), let overview = environment.makeOverviewService() {
            // A new identity per setting change, so the list is loaded again from the new address.
            SectorsContent(service: service, overview: overview)
                .id(environment.revision)
        } else {
            ContentUnavailableView {
                Label("No backend address", systemImage: "network.slash")
            } description: {
                Text("Set the address of the backend under More, Environment, or switch on demo data.")
            }
            .navigationTitle("Sectors")
        }
    }
}

private struct SectorsContent: View {
    @State private var model: SectorsViewModel
    @State private var opened: AnalysisSubject?
    @State private var overview: OverviewModel
    @State private var part = OverviewPart.overview
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any SectorsServicing, overview: any OverviewServicing) {
        _overview = State(initialValue: OverviewModel(area: .sectors, service: overview))
        _model = State(initialValue: SectorsViewModel(service: service))
    }

    var body: some View {
        content
        .background(Theme.background)
        .navigationTitle("Sectors")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(environment.switches.markets(for: "sectors", of: ResearchMarket.self), selection: marketBinding, title: \.title)
        .reorderMode(isAvailable: part == .all && model.canReorder)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Sector")
        .autocorrectionDisabled()
        .navigationDestination(item: $opened) { AnalysisScreen(subject: $0) }
        .task { if model.state == .idle { await model.load() } }
        .task(id: model.market) { await loadOverview() }
        .noticePopup("Could not save", message: model.actionError ?? "", isPresented: actionErrorBinding) {
            model.clearActionError()
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading:
            ProgressView("Loading sectors…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message) where model.sectors.isEmpty:
            ContentUnavailableView {
                Label("Sectors unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }
                    .prominentButton()
            }
        case .loaded where model.isEmpty:
            ContentUnavailableView("No sectors", systemImage: "tray", description: Text("This market has no sectors yet."))
        default:
            list
        }
    }

    private func loadOverview() async { await overview.load(market: model.market == .us ? .us : .india) }

    private var list: some View {
        List {
            OverviewPicker(part: $part)
            if case let .failed(message) = model.state {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Theme.negative)
            }
            // A search looks through the whole list.
            if part == .overview && model.query.isEmpty { summary } else { allSectors }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable {
            await model.load()
            await loadOverview()
        }
    }

    @ViewBuilder private var summary: some View {
        if !model.favorites.isEmpty {
            Section("Favorite sectors") {
                ForEach(model.favorites) { sector in
                    let day = sector.lastGeneratedAt.map { "Analysed " + IpoView.formatDay($0) }
                    OverviewRow(title: sector.name, detail: day ?? "No analysis yet") { opened = model.subject(of: sector) }
                }
            }
        }
        LatestAnalysesSection(overview: overview, item: model.overview) { opened = $0 }
        if !model.notAnalysed.isEmpty {
            Section("Not analysed yet") {
                ForEach(model.notAnalysed) { sector in OverviewRow(title: sector.name) { opened = model.subject(of: sector) } }
            }
        }
    }

    @ViewBuilder private var allSectors: some View {
        ForEach(model.shown) { sector in
            SectorRow(sector: sector, isFavorite: model.favoriteIDs.contains(sector.id)) {
                Task { await model.toggleFavorite(sector) }
            } open: {
                opened = model.subject(of: sector)
            }
            .compactRow()
        }
        .onMove(perform: model.canReorder ? { source, destination in Task { await model.move(from: source, to: destination) } } : nil)
        if model.shown.isEmpty { Text("Nothing matches.").foregroundStyle(Theme.muted).compactRow() }
    }

    private var marketBinding: Binding<ResearchMarket> {
        Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } })
    }

    private var actionErrorBinding: Binding<Bool> {
        Binding(get: { model.actionError != nil }, set: { if !$0 { model.clearActionError() } })
    }
}

#Preview("Demo data") {
    NavigationStack {
        SectorsContent(service: DemoSectorsService(), overview: DemoOverviewService())
    }
    .environment(AppEnvironmentModel(store: DemoSettingsStore()))
    .preferredColorScheme(.dark)
}

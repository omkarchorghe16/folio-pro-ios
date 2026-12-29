import FolioKit
import SwiftUI

/// Sector research: the US or India list with the user's favorites first. A sector opens its AI analyses.
struct SectorsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeSectorsService() {
            // A new identity per setting change, so the list is loaded again from the new address.
            SectorsContent(service: service)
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
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any SectorsServicing) {
        _model = State(initialValue: SectorsViewModel(service: service))
    }

    var body: some View {
        content
        .background(Theme.background)
        .navigationTitle("Sectors")
        .navigationBarTitleDisplayMode(.inline)
        .marketSwitch(environment.switches.markets(for: "sectors", of: ResearchMarket.self), selection: marketBinding, title: \.title)
        .reorderMode(isAvailable: model.canReorder)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Sector")
        .autocorrectionDisabled()
        .navigationDestination(item: $opened) { AnalysisScreen(subject: $0) }
        .task { if model.state == .idle { await model.load() } }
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

    private var list: some View {
        List {
            if case let .failed(message) = model.state {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Theme.negative)
            }
            ForEach(model.shown) { sector in
                SectorRow(sector: sector, isFavorite: model.favoriteIDs.contains(sector.id)) {
                    Task { await model.toggleFavorite(sector) }
                } open: {
                    opened = .sector(id: sector.id, name: sector.name, market: model.market)
                }
                .compactRow()
            }
            .onMove(perform: model.canReorder ? { source, destination in Task { await model.move(from: source, to: destination) } } : nil)
            if model.shown.isEmpty { Text("Nothing matches.").foregroundStyle(Theme.muted).compactRow() }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable { await model.load() }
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
        SectorsContent(service: DemoSectorsService())
    }
    .preferredColorScheme(.dark)
}

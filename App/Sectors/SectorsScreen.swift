import FolioKit
import SwiftUI

/// Sector research: the US or India list with the user's favorites first. Opening a sector's analysis comes in phase 3.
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

    init(service: any SectorsServicing) {
        _model = State(initialValue: SectorsViewModel(service: service))
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Market", selection: marketBinding) {
                ForEach(ResearchMarket.allCases) { market in
                    Text(market.title).tag(market)
                }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .top])
            .padding(.bottom, 8)

            content
        }
        .background(Theme.background)
        .navigationTitle("Sectors")
        .navigationBarTitleDisplayMode(.inline)
        .task { if model.state == .idle { await model.load() } }
        .alert("Could not save", isPresented: actionErrorBinding) {
            Button("OK") { model.clearActionError() }
        } message: {
            Text(model.actionError ?? "")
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
                    .buttonStyle(.borderedProminent)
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
            ForEach(model.arranged) { sector in
                SectorRow(sector: sector, isFavorite: model.favoriteIDs.contains(sector.id)) {
                    Task { await model.toggleFavorite(sector) }
                }
                .listRowBackground(Theme.panel)
            }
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

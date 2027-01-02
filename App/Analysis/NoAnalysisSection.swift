import FolioKit
import SwiftUI

/// What an analysis page shows when nothing is saved: how to get one, and what belongs to the subject (the ETFs of a type, the
/// coins of a group, the industries of a sector), each with an analysis of its own.
struct NoAnalysisSection: View {
    let subject: AnalysisSubject
    let related: [AnalysisSubject]
    let fetch: () -> Void
    let open: (AnalysisSubject) -> Void
    @State private var industries: [AnalysisSubject] = []
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("No analysis yet").font(.headline)
                Text("No analysis is saved for this \(subject.kindName) yet. Fetch AI writes one; it uses the AI service's quota.")
                    .font(.footnote).foregroundStyle(Theme.muted)
                Button("Fetch AI", systemImage: "sparkles", action: fetch).buttonStyle(.compact)
            }
            .padding(.vertical, 6)
            .compactRow()
        }
        .task { await loadIndustries() }
        let rows = related + industries
        if !rows.isEmpty {
            Section(heading) {
                ForEach(rows, id: \.self) { item in
                    OverviewRow(title: title(item), detail: detail(item)) { open(item) }
                }
            }
        } else if case let .sector(id, name, market) = subject {
            Section { IndustriesLink(sectorID: id, sectorName: name, market: market) }
        }
    }

    private var heading: String {
        switch subject {
        case .etfType: "ETFs of this type"
        case .coinGroup: "Coins of this group"
        default: "Industries of this sector"
        }
    }

    private func title(_ item: AnalysisSubject) -> String { if case let .coin(_, symbol) = item { symbol } else { item.title } }

    private func detail(_ item: AnalysisSubject) -> String {
        switch item {
        case let .etf(etf, _): etf.name == etf.symbol ? "" : etf.name
        case let .coin(name, symbol): name == symbol ? "" : name
        default: ""
        }
    }

    /// When they cannot be loaded, the link to their page stays, and that page tells why.
    private func loadIndustries() async {
        guard case let .sector(id, _, market) = subject, let service = environment.makeSectorsService() else { return }
        let found = (try? await service.industries(market: market, sectorID: id)) ?? []
        industries = found.map { .industry(id: $0.id, sectorID: id, name: $0.name, market: market) }
    }
}

struct IndustriesLink: View {
    let sectorID: Int
    let sectorName: String
    let market: ResearchMarket

    var body: some View {
        NavigationLink { IndustriesScreen(sectorID: sectorID, sectorName: sectorName, market: market) } label: {
            Label("Industries of this sector", systemImage: "square.grid.2x2").font(.subheadline)
        }
        .compactRow()
    }
}

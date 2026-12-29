import FolioKit
import SwiftUI

/// The industries of a sector; each has an AI analysis of its own.
struct IndustriesScreen: View {
    let sectorID: Int
    let sectorName: String
    let market: ResearchMarket
    @State private var industries: [ResearchIndustry]?
    @State private var problem: String?
    @State private var query = ""
    @State private var opened: AnalysisSubject?
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        List {
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative).compactRow()
                Button("Retry") { Task { await load() } }.compactRow()
            }
            let shown = (industries ?? []).filter { $0.matches(query) }
            ForEach(shown) { industry in
                Button {
                    opened = .industry(id: industry.id, sectorID: sectorID, name: industry.name, market: market)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(industry.name).font(.subheadline.weight(.semibold))
                            if let about = industry.description, !about.isEmpty {
                                Text(about).font(.caption).foregroundStyle(Theme.muted).oneLine()
                            }
                        }
                        Spacer(minLength: 8)
                        if industry.hasSavedAnalysis {
                            Image(systemName: "sparkles").font(.footnote).foregroundStyle(Theme.accent).accessibilityLabel("Has an analysis")
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the analysis")
                .compactRow()
            }
            if industries != nil, shown.isEmpty {
                Text(query.isEmpty ? "This sector has no industries yet." : "Nothing matches.").foregroundStyle(Theme.muted).compactRow()
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .overlay { if industries == nil, problem == nil { ProgressView("Loading industries…") } }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Industry")
        .autocorrectionDisabled()
        .navigationTitle("\(sectorName) industries")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { if industries == nil { await load() } }
        .navigationDestination(item: $opened) { AnalysisScreen(subject: $0) }
    }

    private func load() async {
        guard let service = environment.makeSectorsService() else { return }
        problem = nil
        do {
            industries = try await service.industries(market: market, sectorID: sectorID)
        } catch is CancellationError {
            return
        } catch {
            problem = "The industries could not be loaded. " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }
}

#Preview {
    NavigationStack { IndustriesScreen(sectorID: 1, sectorName: "Banks", market: .us) }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

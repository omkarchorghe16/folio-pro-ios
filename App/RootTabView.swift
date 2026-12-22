import FolioKit
import SwiftUI

/// The five main areas.
struct RootTabView: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let switches = environment.switches
        TabView {
            // A page the admin switched off for this role is hidden; Search and More always stay.
            if switches.isOn("portfolio") {
                Tab("Portfolio", systemImage: "chart.pie") {
                    PortfolioScreen()
                }
            }
            if switches.isAnyOn(["watchlist-us", "watchlist-india"]) {
                Tab("Watchlists", systemImage: "star") {
                    WatchlistsScreen()
                }
            }
            if switches.isAnyOn(ResearchScreen.keys) {
                Tab("Research", systemImage: "doc.text.magnifyingglass") {
                    ResearchScreen()
                }
            }
            Tab("Search", systemImage: "magnifyingglass") {
                SearchScreen()
            }
            Tab("More", systemImage: "ellipsis") {
                MoreScreen()
            }
        }
        // The list is read when the app opens and each time it comes back to the front (at most every 30 seconds).
        .task(id: environment.revision) { await environment.switches.refresh(using: environment.makeFeaturesService(), force: true) }
        .onChange(of: scenePhase) {
            if scenePhase == .active { Task { await environment.switches.refresh(using: environment.makeFeaturesService()) } }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let savedAt = environment.offline.savedAt {
                Label("Offline: showing data saved \(savedAt.formatted(date: .abbreviated, time: .shortened))",
                      systemImage: "wifi.slash")
                    .font(.footnote)
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(6)
                    .background(Theme.panelRaised)
            }
        }
    }
}

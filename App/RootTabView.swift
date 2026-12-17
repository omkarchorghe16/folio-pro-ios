import FolioKit
import SwiftUI

/// The five main areas.
struct RootTabView: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        TabView {
            Tab("Portfolio", systemImage: "chart.pie") {
                PortfolioScreen()
            }
            Tab("Watchlists", systemImage: "star") {
                WatchlistsScreen()
            }
            Tab("Research", systemImage: "doc.text.magnifyingglass") {
                ResearchScreen()
            }
            Tab("Search", systemImage: "magnifyingglass") {
                SearchScreen()
            }
            Tab("More", systemImage: "ellipsis") {
                MoreScreen()
            }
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

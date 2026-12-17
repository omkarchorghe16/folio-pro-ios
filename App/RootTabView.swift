import SwiftUI

/// The five main areas.
struct RootTabView: View {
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
    }
}

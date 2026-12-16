import SwiftUI

/// The five main areas. Screens still to come show a short note instead of an empty page.
struct RootTabView: View {
    var body: some View {
        TabView {
            Tab("Portfolio", systemImage: "chart.pie") {
                NavigationStack {
                    ComingSoonScreen(title: "Portfolio", detail: "The dashboard, monthly entries and your stock holdings.", phase: "Phase 2")
                }
            }
            Tab("Watchlists", systemImage: "star") {
                NavigationStack {
                    ComingSoonScreen(title: "Watchlists", detail: "Your US and India watchlists with live market data.", phase: "Phase 2")
                }
            }
            Tab("Research", systemImage: "doc.text.magnifyingglass") {
                ResearchScreen()
            }
            Tab("Search", systemImage: "magnifyingglass") {
                NavigationStack {
                    ComingSoonScreen(title: "Search", detail: "Find a US or India stock and open its full analysis.", phase: "Phase 2")
                }
            }
            Tab("More", systemImage: "ellipsis") {
                MoreScreen()
            }
        }
    }
}

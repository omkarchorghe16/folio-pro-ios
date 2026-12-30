import FolioKit
import SwiftUI

/// The research areas of the web app.
struct ResearchScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment
    /// The page keys of the admin's switches for the screens below.
    static let keys = ["sectors", "stocks", "ipo", "etfs", "crypto", "mutual-funds", "compare"]

    private struct Area: Identifiable {
        let key: String
        let name: String
        let detail: String
        let icon: String
        var id: String { key }
    }

    private static let areas = [
        Area(key: "sectors", name: "Sectors", detail: "Industries and leaders", icon: "square.grid.2x2"),
        Area(key: "stocks", name: "Stock screener", detail: "Find stocks that fit", icon: "line.3.horizontal.decrease.circle"),
        Area(key: "ipo", name: "IPO", detail: "New and upcoming listings", icon: "calendar.badge.clock"),
        Area(key: "etfs", name: "ETFs", detail: "By type, with prices", icon: "chart.bar"),
        Area(key: "crypto", name: "Crypto", detail: "Your groups of coins", icon: "bitcoinsign.circle"),
        Area(key: "mutual-funds", name: "Mutual Funds", detail: "India, by category", icon: "banknote"),
        Area(key: "compare", name: "Compare", detail: "Two side by side", icon: "rectangle.split.2x1"),
        Area(key: newsKey, name: "News", detail: "Of your favorite watchlists", icon: "newspaper"),
    ]
    /// Not a page of the web app, so it has no switch of its own: it goes with the watchlists.
    private static let newsKey = "news"

    private func isOn(_ key: String) -> Bool {
        key == Self.newsKey ? !environment.switches.watchlistMarkets().isEmpty : environment.switches.isOn(key)
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 2)
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Self.areas.filter { isOn($0.key) }) { area in
                        NavigationLink { screen(area.key) } label: { tile(area) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(area.name)
                    }
                }
                .padding(.horizontal, 16)
            }
            .themedScroll()
            .navigationTitle("Research")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func tile(_ area: Area) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: area.icon).font(.title3).foregroundStyle(Theme.primary)
            Text(area.name).font(.subheadline.weight(.semibold))
            Text(area.detail).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .contentShape(Rectangle())
    }

    @ViewBuilder private func screen(_ key: String) -> some View {
        switch key {
        case "sectors": SectorsScreen()
        case "stocks": ScreenerScreen()
        case "ipo": IpoScreen()
        case "etfs": EtfScreen()
        case "crypto": CryptoScreen()
        case "compare": CompareScreen()
        case Self.newsKey: NewsScreen()
        default: MutualFundsScreen()
        }
    }
}

#Preview {
    ResearchScreen().environment(AppEnvironmentModel(store: DemoSettingsStore())).preferredColorScheme(.dark)
}

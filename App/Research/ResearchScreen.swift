import FolioKit
import SwiftUI

/// The research areas of the web app.
struct ResearchScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment
    /// The page keys of the admin's switches for the screens below.
    static let keys = ["sectors", "stocks", "ipo", "etfs", "crypto", "mutual-funds"]

    var body: some View {
        let switches = environment.switches
        NavigationStack {
            List {
                if switches.isOn("sectors") {
                    NavigationLink {
                        SectorsScreen()
                    } label: {
                        Label("Sectors", systemImage: "square.grid.2x2")
                    }
                }
                if switches.isOn("stocks") {
                    NavigationLink {
                        ScreenerScreen()
                    } label: {
                        Label("Stock screener", systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
                if switches.isOn("ipo") {
                    NavigationLink {
                        IpoScreen()
                    } label: {
                        Label("IPO", systemImage: "calendar.badge.clock")
                    }
                }
                if switches.isOn("etfs") {
                    NavigationLink {
                        EtfScreen()
                    } label: {
                        Label("ETFs", systemImage: "chart.bar")
                    }
                }
                if switches.isOn("crypto") {
                    NavigationLink {
                        CryptoScreen()
                    } label: {
                        Label("Crypto", systemImage: "bitcoinsign.circle")
                    }
                }
                if switches.isOn("mutual-funds") {
                    NavigationLink {
                        MutualFundsScreen()
                    } label: {
                        Label("Mutual Funds", systemImage: "banknote")
                    }
                }
            }
            .themedScroll()
            .navigationTitle("Research")
        }
    }
}

#Preview {
    ResearchScreen()
}

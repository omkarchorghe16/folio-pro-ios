import SwiftUI

/// The research areas of the web app. IPO is still planned.
struct ResearchScreen: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    SectorsScreen()
                } label: {
                    Label("Sectors", systemImage: "square.grid.2x2")
                }
                planned("IPO", "calendar.badge.clock", "Upcoming and recent IPOs with AI analysis.")
                NavigationLink {
                    EtfScreen()
                } label: {
                    Label("ETFs", systemImage: "chart.bar")
                }
                NavigationLink {
                    CryptoScreen()
                } label: {
                    Label("Crypto", systemImage: "bitcoinsign.circle")
                }
                NavigationLink {
                    MutualFundsScreen()
                } label: {
                    Label("Mutual Funds", systemImage: "banknote")
                }
            }
            .themedScroll()
            .navigationTitle("Research")
        }
    }

    private func planned(_ title: String, _ symbol: String, _ detail: String) -> some View {
        NavigationLink {
            ComingSoonScreen(title: title, detail: detail, phase: "Phase 3")
        } label: {
            Label(title, systemImage: symbol)
        }
    }
}

#Preview {
    ResearchScreen()
}

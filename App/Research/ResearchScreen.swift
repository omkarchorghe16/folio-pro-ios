import SwiftUI

/// The research areas of the web app. Sectors and ETFs work; the rest are planned.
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
                planned("Crypto", "bitcoinsign.circle", "Your coins and groups with AI analysis.")
                planned("Mutual Funds", "banknote", "Every fund by type and category.")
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

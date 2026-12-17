import SwiftUI

/// The research areas of the web app.
struct ResearchScreen: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    SectorsScreen()
                } label: {
                    Label("Sectors", systemImage: "square.grid.2x2")
                }
                NavigationLink {
                    IpoScreen()
                } label: {
                    Label("IPO", systemImage: "calendar.badge.clock")
                }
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
}

#Preview {
    ResearchScreen()
}

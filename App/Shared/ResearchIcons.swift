import FolioKit
import SwiftUI

/// The research sites of a stock, ETF or fund as their own icons, as on the web, without those an admin switched off; the name is
/// read by VoiceOver.
struct ResearchIcons: View {
    let symbol: String
    let links: [ResearchLink]
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(environment.switches.allowed(links)) { link in
                Link(destination: link.url) {
                    // The icons are fixed pictures without text, so they keep their size.
                    Image(link.icon ?? "").resizable().scaledToFit().frame(width: 22, height: 22)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .frame(width: 36, height: 36)
                        .background(Theme.buttonFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(symbol) on \(link.name)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    ResearchIcons(symbol: "AAA", links: ResearchLinks.links(market: .india, symbol: "AAA", name: "Alpha", exchange: nil))
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .padding().background(Theme.panel).preferredColorScheme(.dark)
}

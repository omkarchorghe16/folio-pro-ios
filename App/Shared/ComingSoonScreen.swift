import SwiftUI

/// Placeholder for a screen that is planned but not built yet.
struct ComingSoonScreen: View {
    let title: String
    let detail: String
    let phase: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "hammer")
        } description: {
            Text("\(detail)\nPlanned for \(phase).")
        }
        .background(Theme.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        ComingSoonScreen(title: "Watchlists", detail: "Your US and India watchlists.", phase: "Phase 2")
    }
}

import FolioKit
import SwiftUI

/// The market picker of a page, with only the markets the admin left on for this role. With one market left there is nothing to
/// pick, so no picker is shown; `current` moves to the first market left when the one shown was switched off.
struct MarketPicker<Market: Hashable & Identifiable & Sendable>: View {
    let allowed: [Market]
    @Binding var selection: Market
    let title: (Market) -> String
    let select: (Market) -> Void
    /// Space around the picker, for a picker above a list; off when it sits in a list row.
    var padded = true

    var body: some View {
        Group {
            if allowed.count > 1 {
                Picker("Market", selection: $selection) {
                    ForEach(allowed) { Text(title($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(padded ? [.horizontal, .top] : [])
                .padding(.bottom, padded ? 8 : 0)
            }
        }
        .task(id: allowed) {
            if let first = allowed.first, !allowed.contains(selection) { select(first) }
        }
    }
}

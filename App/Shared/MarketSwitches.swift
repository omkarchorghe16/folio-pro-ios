import FolioKit
import SwiftUI

/// The market switch of a page, in the navigation bar so it takes no room from the list, with only the markets the admin left on
/// for this role. With one market left there is nothing to pick, so none is shown; the selection moves to the first market left
/// when the one shown was switched off.
private struct MarketSwitch<Market: Hashable & Identifiable & Sendable>: ViewModifier {
    let allowed: [Market]
    @Binding var selection: Market
    let title: (Market) -> String
    let replacesTitle: Bool

    func body(content: Content) -> some View {
        content
            .toolbar {
                if allowed.count > 1 {
                    if replacesTitle {
                        ToolbarItem(placement: .principal) {
                            picker.pickerStyle(.segmented).frame(width: 150)
                        }
                    } else {
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu {
                                picker.pickerStyle(.inline)
                            } label: {
                                HStack(spacing: 3) {
                                    Text(title(selection)).font(.subheadline.weight(.semibold))
                                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                                }
                            }
                            .accessibilityLabel("Market: \(title(selection))")
                        }
                    }
                }
            }
            .task(id: allowed) {
                if let first = allowed.first, !allowed.contains(selection) { selection = first }
            }
    }

    private var picker: some View {
        Picker("Market", selection: $selection) {
            ForEach(allowed) { Text(title($0)).tag($0) }
        }
    }
}

extension View {
    /// `replacesTitle`: a segmented switch in place of the title, for a tab's first page (the tab bar names it). A page opened
    /// from another keeps its title and gets a small menu.
    func marketSwitch<Market: Hashable & Identifiable & Sendable>(
        _ allowed: [Market], selection: Binding<Market>, title: @escaping (Market) -> String, replacesTitle: Bool = false
    ) -> some View {
        modifier(MarketSwitch(allowed: allowed, selection: selection, title: title, replacesTitle: replacesTitle))
    }
}

import SwiftUI

/// A clear "Reorder" button for a screen with lists that can be dragged into your own order. Pressing it shows a drag handle
/// on every row of the list (drag a row above or below the others); "Done" puts the screen back to normal. Each move is saved
/// at once by the list's own `onMove`.
struct ReorderModeModifier: ViewModifier {
    let isAvailable: Bool
    @State private var mode: EditMode = .inactive

    func body(content: Content) -> some View {
        content
            .environment(\.editMode, $mode)
            .toolbar {
                if isAvailable {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(mode.isEditing ? "Done" : "Reorder", systemImage: mode.isEditing ? "checkmark" : "arrow.up.arrow.down") {
                            withAnimation { mode = mode.isEditing ? .inactive : .active }
                        }
                        .accessibilityHint(mode.isEditing ? "Stops moving rows" : "Shows handles to drag rows up or down")
                    }
                }
            }
            .onChange(of: isAvailable) { _, available in
                if !available { mode = .inactive }
            }
    }
}

extension View {
    /// Adds the Reorder / Done button to the navigation bar while `isAvailable`.
    func reorderMode(isAvailable: Bool = true) -> some View {
        modifier(ReorderModeModifier(isAvailable: isAvailable))
    }
}

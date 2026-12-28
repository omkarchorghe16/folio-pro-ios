import SwiftUI

/// A form row with a label on the left and a text field on the right. A tap anywhere on the row starts typing: since iOS 27 the
/// whole row is announced as the field, so VoiceOver taps its middle and not the field itself.
struct LabeledField<Field: View>: View {
    let label: String
    @ViewBuilder let field: Field
    @FocusState private var isFocused: Bool

    init(_ label: String, @ViewBuilder field: () -> Field) {
        self.label = label
        self.field = field()
    }

    var body: some View {
        LabeledContent(label) { field.focused($isFocused) }
            .contentShape(Rectangle())
            .onTapGesture { isFocused = true }
    }
}

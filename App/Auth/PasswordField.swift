import SwiftUI

/// A password field with an eye button inside it, on the right, that shows or hides what is typed. Used by every screen
/// that asks for a password.
struct PasswordField: View {
    let title: String
    @Binding var text: String
    var contentType: UITextContentType = .password
    var submitLabel: SubmitLabel = .done
    var focused: FocusState<Bool>.Binding?
    var onSubmit: () -> Void = {}
    @State private var shown = false
    @FocusState private var ownFocus: Bool

    var body: some View {
        HStack(spacing: 4) {
            field
                .textContentType(contentType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(submitLabel)
                .onSubmit(onSubmit)
                .modifier(OptionalFocus(binding: focused, own: $ownFocus))
            Button {
                shown.toggle()
            } label: {
                Image(systemName: shown ? "eye.slash" : "eye")
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            // Borderless, so only the eye is tapped and not the whole row of a Form.
            .buttonStyle(.borderless)
            .accessibilityLabel(shown ? "Hide password" : "Show password")
        }
    }

    @ViewBuilder private var field: some View {
        if shown {
            TextField(title, text: $text)
        } else {
            SecureField(title, text: $text)
        }
    }
}

private struct OptionalFocus: ViewModifier {
    let binding: FocusState<Bool>.Binding?
    let own: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        if let binding {
            content.focused(binding)
        } else {
            content.focused(own)
        }
    }
}

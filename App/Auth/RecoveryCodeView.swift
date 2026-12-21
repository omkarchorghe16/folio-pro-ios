import SwiftUI

/// Shows a recovery code once, with Copy and Share, and a switch to say it is saved. The code is the only way to reset a
/// forgotten password without email, and the service keeps just a hash of it, so it cannot be shown again.
struct RecoveryCodeView: View {
    let code: String
    var heading = "Your recovery code"
    @Binding var saved: Bool
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacing) {
            Text(heading).font(.headline)
            Text("If you forget your password, this code and your email let you choose a new one. It is shown only now and cannot be shown again. Keep it somewhere safe, such as a password manager. Anyone who has it can reset your password.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            Text(code)
                .font(.system(.title2, design: .monospaced, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding()
                .background(Theme.panelRaised, in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
                .textSelection(.enabled)
                .accessibilityLabel("Recovery code \(code.map(String.init).joined(separator: " "))")
            HStack {
                Button(copied ? "Copied" : "Copy", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = code
                    copied = true
                }
                .buttonStyle(.bordered)
                ShareLink(item: "Folio Pro recovery code: \(code)") {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
            Toggle("I have saved my recovery code", isOn: $saved)
        }
    }
}

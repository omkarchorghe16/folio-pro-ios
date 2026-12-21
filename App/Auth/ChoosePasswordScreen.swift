import FolioKit
import SwiftUI

/// Shown instead of the app after an admin gave the person a temporary password: they choose their own before going on.
struct ChoosePasswordScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeAccountsService() {
            ChoosePasswordContent(model: AccountSecurityViewModel(service: service, session: environment.session))
        }
    }
}

private struct ChoosePasswordContent: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @State var model: AccountSecurityViewModel
    @State private var current = ""
    @State private var new = ""
    @State private var confirm = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("An administrator gave you a temporary password. Enter it, then choose a password only you know: 8 to 72 characters, with a letter and a digit.")
                        .foregroundStyle(Theme.muted)
                }
                Section {
                    SecureField("Temporary password", text: $current).textContentType(.password)
                    problem("currentPassword")
                    SecureField("New password", text: $new).textContentType(.newPassword)
                    problem("newPassword")
                    SecureField("Confirm new password", text: $confirm).textContentType(.newPassword)
                    problem("confirmPassword")
                }
                if let error = model.error { Section { Text(error).foregroundStyle(Theme.negative) } }
                Section {
                    Button(model.isWorking ? "Saving…" : "Save my password") {
                        Task { await model.changePassword(current: current, new: new, confirm: confirm) }
                    }
                    .disabled(model.isWorking)
                    Button("Sign out", role: .destructive) { Task { await environment.session.signOut() } }
                }
            }
            .themedScroll()
            .navigationTitle("Choose your password")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    @ViewBuilder private func problem(_ key: String) -> some View {
        if let message = model.fieldErrors[key] {
            Text(message).font(.footnote).foregroundStyle(Theme.negative)
        }
    }
}

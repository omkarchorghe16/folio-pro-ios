import FolioKit
import SwiftUI

/// Chooses a new password with the recovery code from registration: email, code and a new password. No email is sent. The code
/// works once; the screen then shows the new code, which the person must save before leaving.
struct ForgotPasswordScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeAccountsService() {
            ForgotPasswordContent(service: service)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct ForgotPasswordContent: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: ForgotPasswordViewModel
    @State private var codeSaved = false

    init(service: any AccountsServicing) {
        _model = State(initialValue: ForgotPasswordViewModel(service: service))
    }

    var body: some View {
        Form {
            if let code = model.newCode {
                Section {
                    Label("Your password was changed and you were signed out everywhere.", systemImage: "checkmark.circle")
                        .foregroundStyle(Theme.positive)
                    RecoveryCodeView(code: code, heading: "Your new recovery code", saved: $codeSaved)
                }
                Section { Button("Go to sign in") { dismiss() }.disabled(!codeSaved) }
            } else {
                Section {
                    Text("Enter your email, the recovery code you saved when you registered, and a new password. No email is sent.")
                        .foregroundStyle(Theme.muted)
                }
                Section {
                    TextField("Email", text: $model.email)
                        .textContentType(.username).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    problem("email")
                    TextField("Recovery code", text: $model.recoveryCode)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    problem("recoveryCode")
                    PasswordField(title: "New password", text: $model.newPassword, contentType: .newPassword)
                    problem("newPassword")
                    PasswordField(title: "Confirm new password", text: $model.confirmPassword, contentType: .newPassword)
                    problem("confirmPassword")
                }
                if let error = model.error {
                    Section { Text(error).foregroundStyle(Theme.negative) }
                }
                Section {
                    Button {
                        Task { await model.submit() }
                    } label: {
                        HStack {
                            if model.isWorking { ProgressView() }
                            Text(model.isWorking ? "Changing…" : "Change password").frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(model.isWorking)
                } footer: {
                    Text("No recovery code? Ask the administrator to give you a temporary password.")
                }
            }
        }
        .themedScroll()
        .navigationTitle("Forgot password")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(model.newCode != nil)
    }

    @ViewBuilder private func problem(_ key: String) -> some View {
        if let message = model.fieldErrors[key] {
            Text(message).font(.footnote).foregroundStyle(Theme.negative).accessibilityLabel("Error: \(message)")
        }
    }
}

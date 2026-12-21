import FolioKit
import SwiftUI

/// The signed-in person: name and email, Face ID to open the app, password, recovery code, email and sign out.
struct AccountScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @Environment(AppLock.self) private var lock

    var body: some View {
        if let service = environment.makeAccountsService() {
            AccountContent(model: AccountSecurityViewModel(service: service, session: environment.session), lock: lock)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct AccountContent: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @State var model: AccountSecurityViewModel
    let lock: AppLock
    @State private var confirmSignOut = false

    var body: some View {
        Form {
            Section {
                if let account = model.account {
                    LabeledContent("Name", value: account.fullName)
                    LabeledContent("Email", value: account.email)
                } else if environment.session.isAdmin {
                    LabeledContent("Signed in as", value: "Admin")
                }
                if let error = model.error { Text(error).foregroundStyle(Theme.negative) }
            }
            if lock.isAvailable {
                Section {
                    Toggle("Use \(lock.methodName) to open the app", isOn: lockBinding)
                } footer: {
                    Text("Folio Pro asks for \(lock.methodName) (or your passcode) when it opens and each time it comes back from the background. You stay signed in; no password is stored for this.")
                }
            }
            if !environment.session.isAdmin {
                Section("Security") {
                    NavigationLink("Change password") { ChangePasswordScreen(model: model) }
                    NavigationLink {
                        RecoveryCodeScreen(model: model)
                    } label: {
                        LabeledContent("Recovery code", value: model.needsRecoveryCode ? "Not made yet" : "")
                    }
                    NavigationLink("Change email") { ChangeEmailScreen(model: model) }
                }
            }
            Section {
                Button("Sign out", role: .destructive) { confirmSignOut = true }
            }
        }
        .themedScroll()
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .task { if !environment.session.isAdmin { await model.load() } }
        .confirmationDialog("Sign out of Folio Pro?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { Task { await environment.session.signOut() } }
        }
    }

    private var lockBinding: Binding<Bool> {
        Binding(get: { lock.isEnabled }, set: { value in Task { await lock.setEnabled(value) } })
    }
}

private struct ChangePasswordScreen: View {
    @Bindable var model: AccountSecurityViewModel
    @State private var current = ""
    @State private var new = ""
    @State private var confirm = ""

    var body: some View {
        Form {
            Section {
                SecureField("Current password", text: $current).textContentType(.password)
                problem("currentPassword")
                SecureField("New password", text: $new).textContentType(.newPassword)
                problem("newPassword")
                SecureField("Confirm new password", text: $confirm).textContentType(.newPassword)
                problem("confirmPassword")
            } footer: {
                Text("8 to 72 characters, with a letter and a digit. Changing it signs you out everywhere else.")
            }
            status
            Section {
                Button(model.isWorking ? "Changing…" : "Change password") {
                    Task {
                        if await model.changePassword(current: current, new: new, confirm: confirm) {
                            current = ""; new = ""; confirm = ""
                        }
                    }
                }
                .disabled(model.isWorking)
            }
        }
        .themedScroll()
        .navigationTitle("Change password")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func problem(_ key: String) -> some View {
        if let message = model.fieldErrors[key] { Text(message).font(.footnote).foregroundStyle(Theme.negative) }
    }

    @ViewBuilder private var status: some View {
        if let error = model.error { Section { Text(error).foregroundStyle(Theme.negative) } }
        if let message = model.message { Section { Text(message).foregroundStyle(Theme.positive) } }
    }
}

private struct RecoveryCodeScreen: View {
    @Bindable var model: AccountSecurityViewModel
    @State private var password = ""
    @State private var saved = false

    var body: some View {
        Form {
            if let code = model.newCode {
                Section {
                    RecoveryCodeView(code: code, heading: "Your new recovery code", saved: $saved)
                }
                Section {
                    Button("Done") { model.dismissCode(); saved = false }.disabled(!saved)
                }
            } else {
                Section {
                    if model.needsRecoveryCode {
                        Text("You have no recovery code yet. Make one now: without it you cannot reset a forgotten password yourself.")
                            .foregroundStyle(Theme.accent)
                    } else {
                        Text("The recovery code lets you choose a new password if you forget it. We keep only a scrambled copy, so we cannot show it again. Lost it? Make a new one: the old code stops working.")
                            .foregroundStyle(Theme.muted)
                    }
                }
                Section {
                    SecureField("Your password", text: $password).textContentType(.password)
                    if let message = model.fieldErrors["currentPassword"] {
                        Text(message).font(.footnote).foregroundStyle(Theme.negative)
                    }
                }
                if let error = model.error { Section { Text(error).foregroundStyle(Theme.negative) } }
                Section {
                    Button(model.isWorking ? "Making…" : (model.needsRecoveryCode ? "Make my recovery code" : "Make a new recovery code")) {
                        Task { if await model.makeRecoveryCode(password: password) { password = "" } }
                    }
                    .disabled(model.isWorking)
                }
            }
        }
        .themedScroll()
        .navigationTitle("Recovery code")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ChangeEmailScreen: View {
    @Bindable var model: AccountSecurityViewModel
    @State private var newEmail = ""
    @State private var password = ""

    var body: some View {
        Form {
            Section {
                if let account = model.account { LabeledContent("Now", value: account.email) }
                TextField("New email", text: $newEmail)
                    .textContentType(.emailAddress).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                problem("newEmail")
                SecureField("Your password", text: $password).textContentType(.password)
                problem("password")
            } footer: {
                Text("The change happens at once and no email is sent, so type it carefully: it is also how you reset a forgotten password.")
            }
            if let error = model.error { Section { Text(error).foregroundStyle(Theme.negative) } }
            if let message = model.message { Section { Text(message).foregroundStyle(Theme.positive) } }
            Section {
                Button(model.isWorking ? "Changing…" : "Change email") {
                    Task { if await model.changeEmail(to: newEmail, password: password) { newEmail = ""; password = "" } }
                }
                .disabled(model.isWorking)
            }
        }
        .themedScroll()
        .navigationTitle("Change email")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func problem(_ key: String) -> some View {
        if let message = model.fieldErrors[key] { Text(message).font(.footnote).foregroundStyle(Theme.negative) }
    }
}

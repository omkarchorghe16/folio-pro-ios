import FolioKit
import SwiftUI

/// Registration with only what is needed: names, email, password and country. Date of birth and the investment focus are
/// optional and can be added on the web. When it works the recovery code is shown once.
struct RegisterScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeAccountsService() {
            RegisterContent(service: service)
        } else {
            ContentUnavailableView {
                Label("No backend address", systemImage: "network.slash")
            } description: {
                Text("Set the address of the backend under More, Environment.")
            }
        }
    }
}

private struct RegisterContent: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: RegistrationViewModel
    @State private var showPassword = false
    @State private var codeSaved = false

    init(service: any AccountsServicing) {
        _model = State(initialValue: RegistrationViewModel(service: service))
    }

    var body: some View {
        Group {
            if let code = model.recoveryCode {
                doneForm(code)
            } else if let loadError = model.loadError {
                ContentUnavailableView {
                    Label("The form could not load", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(loadError)
                } actions: {
                    Button("Try again") { Task { await model.load() } }
                }
            } else if model.isLoading && model.countries.isEmpty {
                ProgressView("Loading the registration form…")
            } else {
                form
            }
        }
        .background(Theme.background)
        .navigationTitle("Create account")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(model.recoveryCode != nil)
        .task { if model.countries.isEmpty { await model.load() } }
    }

    private func doneForm(_ code: String) -> some View {
        Form {
            Section {
                Label("You are registered", systemImage: "checkmark.circle").foregroundStyle(Theme.positive).font(.headline)
                RecoveryCodeView(code: code, saved: $codeSaved)
            }
            Section {
                Button("Go to sign in") { dismiss() }.disabled(!codeSaved)
            }
        }
        .themedScroll()
    }

    private var form: some View {
        Form {
            Section("About you") {
                field("First name", text: $model.firstName, key: "firstName", content: .givenName)
                field("Last name", text: $model.lastName, key: "lastName", content: .familyName)
                field("Email", text: $model.email, key: "email", content: .emailAddress, keyboard: .emailAddress)
            }
            Section {
                secure("Password", text: $model.password, key: "password")
                secure("Confirm password", text: $model.confirmPassword, key: "confirmPassword")
                Toggle("Show the passwords", isOn: $showPassword)
            } header: {
                Text("Password")
            } footer: {
                Text("8 to 72 characters, with a letter and a digit. Not a common password and not your name.")
            }
            Section("Where you live") {
                Picker("Country", selection: $model.countryCode) {
                    Text("Choose a country").tag("")
                    ForEach(model.countries) { Text($0.name).tag($0.code) }
                }
                .onChange(of: model.countryCode) { model.countryChanged() }
                if let message = model.fieldErrors["countryCode"] { errorText(message) }
                if !model.states.isEmpty {
                    Picker("State", selection: $model.stateCode) {
                        Text("Choose a state").tag("")
                        ForEach(model.states) { Text($0.name).tag($0.code) }
                    }
                    if let message = model.fieldErrors["stateCode"] { errorText(message) }
                }
            }
            if let error = model.error {
                Section { errorText(error) }
            }
            Section {
                Button {
                    Task { await model.submit() }
                } label: {
                    HStack {
                        if model.isWorking { ProgressView() }
                        Text(model.isWorking ? "Creating your account…" : "Create account").frame(maxWidth: .infinity)
                    }
                }
                .disabled(model.isWorking)
            } footer: {
                Text("No email is sent. You get a recovery code instead, to reset a forgotten password. Nothing in this app is investment advice.")
            }
        }
        .themedScroll()
    }

    @ViewBuilder
    private func field(
        _ title: String, text: Binding<String>, key: String, content: UITextContentType, keyboard: UIKeyboardType = .default
    ) -> some View {
        TextField(title, text: text)
            .textContentType(content)
            .keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .emailAddress ? .never : .words)
            .autocorrectionDisabled()
        if let message = model.fieldErrors[key] { errorText(message) }
    }

    @ViewBuilder
    private func secure(_ title: String, text: Binding<String>, key: String) -> some View {
        Group {
            if showPassword { TextField(title, text: text) } else { SecureField(title, text: text) }
        }
        .textContentType(.newPassword)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        if let message = model.fieldErrors[key] { errorText(message) }
    }

    private func errorText(_ message: String) -> some View {
        Text(message).font(.footnote).foregroundStyle(Theme.negative).accessibilityLabel("Error: \(message)")
    }
}

import FolioKit
import SwiftUI

/// The first screen of a signed-out app: email and password, with links to register and to the forgotten password help.
/// The admin signs in here with the name `admin` (no `@`).
struct SignInScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @State private var model: SignInViewModel?
    @State private var showPassword = false

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    SignInForm(model: model, showPassword: $showPassword, notice: environment.session.notice)
                } else {
                    Color.clear
                }
            }
            .background(Theme.background)
            .navigationTitle("Folio Pro")
            .task { if model == nil { model = SignInViewModel(session: environment.session) } }
        }
    }
}

private struct SignInForm: View {
    @Bindable var model: SignInViewModel
    @Binding var showPassword: Bool
    let notice: String?
    @FocusState private var focus: Field?

    private enum Field { case identifier, password }

    var body: some View {
        Form {
            Section {
                Text("Sign in to your investment dashboard.").foregroundStyle(Theme.muted)
                if let notice {
                    Label(notice, systemImage: "info.circle").foregroundStyle(Theme.accent)
                }
            }
            Section {
                TextField("Email", text: $model.identifier)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .identifier)
                    .submitLabel(.next)
                    .onSubmit { focus = .password }
                Group {
                    if showPassword { TextField("Password", text: $model.password) } else { SecureField("Password", text: $model.password) }
                }
                .textContentType(.password)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit { Task { await model.submit() } }
                Toggle("Show the password", isOn: $showPassword)
            }
            if let error = model.error {
                Section { Text(error).foregroundStyle(Theme.negative).accessibilityLabel("Error: \(error)") }
            }
            Section {
                Button {
                    Task { await model.submit() }
                } label: {
                    HStack {
                        if model.isWorking { ProgressView() }
                        Text(model.isWorking ? "Signing in…" : "Sign in").frame(maxWidth: .infinity)
                    }
                }
                .disabled(model.isWorking)
                NavigationLink("Forgot password?") { ForgotPasswordScreen() }
                NavigationLink("Create an account") { RegisterScreen() }
            }
        }
        .themedScroll()
    }
}

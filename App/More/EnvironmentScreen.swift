import FolioKit
import SwiftUI

/// Chooses the backend: Dev (the Mac on the local network) or Production (not available yet), or demo data.
struct EnvironmentScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @State private var check: Check = .idle

    private enum Check: Equatable {
        case idle
        case running
        case connected
        case failed(String)
    }

    var body: some View {
        @Bindable var environment = environment
        Form {
            Section {
                Picker("Environment", selection: $environment.settings.selected) {
                    ForEach(FolioEnvironment.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            if environment.settings.selected == .dev {
                Section {
                    TextField("host:port", text: $environment.settings.devHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    addressNote(for: environment.settings)
                } header: {
                    Text("Dev address")
                } footer: {
                    Text("The Mac's name or address and port 8090, for example your-mac.local:8090. The phone and the Mac must be on the same Wi-Fi.")
                }
            } else {
                Section {
                    TextField("https://", text: $environment.settings.productionAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    addressNote(for: environment.settings)
                } header: {
                    Text("Production address")
                } footer: {
                    Text("Production is not ready yet. It will need an https address and sign-in.")
                }
            }

            Section {
                Toggle("Use demo data", isOn: $environment.settings.useDemoData)
            } footer: {
                Text("Shows sample sectors without calling a backend.")
            }

            Section {
                Button("Clear saved data", role: .destructive) { environment.clearSavedData() }
            } footer: {
                Text("The last answers, including your portfolio, are kept on this phone to show when the backend cannot be reached.")
            }

            Section {
                Button {
                    Task { await testConnection() }
                } label: {
                    HStack {
                        Text("Test connection")
                        Spacer()
                        checkIndicator
                    }
                }
                .disabled(environment.client == nil || check == .running)
            } footer: {
                if case let .failed(message) = check {
                    Text(message).foregroundStyle(Theme.negative)
                }
            }
        }
        .themedScroll()
        .navigationTitle("Environment")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: environment.revision) { check = .idle }
    }

    @ViewBuilder private func addressNote(for settings: EnvironmentSettings) -> some View {
        if let url = settings.baseURL {
            Text(url.absoluteString).font(.footnote).foregroundStyle(Theme.muted)
        } else {
            Text("Not a valid address").font(.footnote).foregroundStyle(Theme.negative)
        }
    }

    @ViewBuilder private var checkIndicator: some View {
        switch check {
        case .idle: EmptyView()
        case .running: ProgressView()
        case .connected: Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.positive)
        case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.negative)
        }
    }

    private func testConnection() async {
        check = .running
        do {
            _ = try await environment.checkConnection()
            check = .connected
        } catch {
            check = .failed((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }
}

#Preview {
    NavigationStack {
        EnvironmentScreen()
    }
    .environment(AppEnvironmentModel())
    .preferredColorScheme(.dark)
}

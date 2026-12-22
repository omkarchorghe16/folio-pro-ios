import FolioKit
import SwiftUI

/// The choices that follow the account to every device: saved with the account, so the web app shows the same. Amounts and the
/// AI provider also change what this app does; the rest is kept for the web app's formats.
struct SettingsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makePreferencesService() {
            SettingsContent(model: SettingsViewModel(service: service))
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct SettingsContent: View {
    @State var model: SettingsViewModel
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        Form {
            if let error = model.error {
                Section {
                    Text(error).foregroundStyle(Theme.negative)
                    if !model.isLoaded { Button("Retry") { Task { await model.load() } } }
                }
                .listRowBackground(Theme.panel)
            }
            Section {
                choice("Market to show first", \.defaultMarket, [("US", "US"), ("INDIA", "India")])
                Toggle("Hide amounts when the app opens", isOn: binding(\.hideAmounts))
                    .frame(minHeight: 44)
                choice("Date format", \.dateFormat, [("DMY", "19 Dec 2026"), ("MDY", "Dec 19, 2026"), ("ISO", "2026-12-19")])
                choice("Number format", \.numberFormat, [("AUTO", "Automatic"), ("INTERNATIONAL", "1,234,567"), ("INDIAN", "12,34,567")])
                choice("AI provider for new analyses", \.aiProvider, providerOptions)
            } header: {
                Text("Preferences")
            } footer: {
                Text("Saved with your account, so they follow you to the web app and every device. Gemini falls back to Groq if it gives nothing. Claude is paid and for admins only.")
            }
            .listRowBackground(Theme.panel)
            .disabled(!model.isLoaded)
        }
        .themedScroll()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .task { await environment.refreshClaude() }
        .task { if !model.isLoaded { await model.load() } }
    }

    private var providerOptions: [(String, String)] {
        var options = [("GEMINI", "Gemini, then Groq"), ("GROQ", "Groq")]
        if environment.claude.isAvailable || model.preferences.aiProvider == "CLAUDE" {
            options.append(("CLAUDE", "Claude (paid), then Gemini, then Groq"))
        }
        return options
    }

    private func binding(_ path: WritableKeyPath<Preferences, Bool>) -> Binding<Bool> {
        Binding(get: { model.preferences[keyPath: path] }, set: { value in Task { await model.change { $0[keyPath: path] = value } } })
    }

    private func choice(_ title: String, _ path: WritableKeyPath<Preferences, String>, _ options: [(String, String)]) -> some View {
        Picker(title, selection: Binding(
            get: { model.preferences[keyPath: path] },
            set: { value in Task { await model.change { $0[keyPath: path] = value } } })
        ) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
        .frame(minHeight: 44)
    }
}

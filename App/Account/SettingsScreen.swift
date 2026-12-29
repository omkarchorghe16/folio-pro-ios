import FolioKit
import SwiftUI

/// The choices that follow the account to every device: saved with the account, so the web app shows the same. Market and
/// hidden amounts change what this app does too; the rest is kept for the web app's formats.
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
                .compactRow()
            }
            Section {
                choice("Market to show first", \.defaultMarket, [("US", "US"), ("INDIA", "India")])
                Toggle("Hide amounts when the app opens, and on the widget", isOn: binding(\.hideAmounts))
                    .frame(minHeight: 44)
                choice("Date format", \.dateFormat, [("DMY", "19 Dec 2026"), ("MDY", "Dec 19, 2026"), ("ISO", "2026-12-19")])
                choice("Number format", \.numberFormat, [("AUTO", "Automatic"), ("INTERNATIONAL", "1,234,567"), ("INDIAN", "12,34,567")])
            } header: {
                Text("Preferences")
            } footer: {
                Text("Saved with your account, so they follow you to the web app and every device.")
            }
            .compactRow()
            .disabled(!model.isLoaded)
        }
        .themedScroll()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .task { if !model.isLoaded { await model.load() } }
        .onChange(of: model.preferences.hideAmounts) { _, hidden in
            if model.isLoaded, !environment.settings.useDemoData { environment.widget.setAmountsHidden(hidden) }
        }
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

import FolioKit
import SwiftUI

/// AI providers (admin only): the switches and use of the free ones, then the switch and the model of Claude, the paid provider. Claude is off until it is switched on here,
/// only an admin can use it, and it needs an API key in the market feed service.
struct ClaudeSettingsScreen: View {
    @State private var model: ClaudeSettingsViewModel
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any AIProvidersServicing) {
        _model = State(initialValue: ClaudeSettingsViewModel(service: service))
    }

    var body: some View {
        Form {
            Section {
                Text("Gemini and Groq are free and open to everyone. Claude is paid and for admins only: Anthropic charges every analysis to the API key's account, so set a monthly spending limit in the Claude Console.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            .listRowBackground(Theme.panel)
            if let operations = environment.makeAdminOperationsService() { AIUsageSections(service: operations) }
            if let error = model.error {
                Section { Text(error).foregroundStyle(Theme.negative) }.listRowBackground(Theme.panel)
            }
            if let settings = model.settings {
                if !settings.configured {
                    Section {
                        Text("No API key is set in the market feed service, so Claude cannot answer yet. Add claude.api-key to its application-secrets.yml and restart it.")
                            .foregroundStyle(Theme.negative)
                    }
                    .listRowBackground(Theme.panel)
                }
                Section {
                    Toggle(isOn: Binding(get: { settings.enabled }, set: { save(enabled: $0, model: settings.model) })) {
                        Label("Turn Claude on for admins", systemImage: "sparkles")
                    }
                    .frame(minHeight: 44)
                    .disabled(model.isSaving)
                } footer: {
                    Text("Every analysis has one Fetch AI button, which asks Gemini, then Groq. Claude is not asked by it, on or off.")
                }
                .listRowBackground(Theme.panel)
                Section("Model") {
                    ForEach(settings.models) { option in
                        Button {
                            save(enabled: settings.enabled, model: option.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.label).font(.headline)
                                    Text(option.note).font(.caption).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                if option.id == settings.model { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isSaving)
                        .accessibilityAddTraits(option.id == settings.model ? .isSelected : [])
                    }
                }
                .listRowBackground(Theme.panel)
            } else if model.error == nil {
                Section { ProgressView() }.listRowBackground(Theme.panel)
            }
            if let message = model.message {
                Section { Text(message).foregroundStyle(Theme.positive) }.listRowBackground(Theme.panel)
            }
        }
        .themedScroll()
        .navigationTitle("AI providers")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
    }

    private func save(enabled: Bool, model choice: String) {
        Task {
            await model.save(enabled: enabled, model: choice)
        }
    }
}

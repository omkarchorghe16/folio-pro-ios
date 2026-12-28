import FolioKit
import SwiftUI

/// The admin tools: accounts and page access, the website details, the AI prompts, and the backend's jobs and checks.
struct AdminScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeAdminService() {
            AdminContent(service: service).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct AdminContent: View {
    @State private var model: AdminViewModel
    @State private var edited: PromptSummary?
    @State private var confirming: AdminAction?
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any AdminServicing) {
        _model = State(initialValue: AdminViewModel(service: service))
    }

    var body: some View {
        List {
            Section {
                Text(environment.settings.useDemoData ? "Demo data: nothing is sent."
                     : "Acts on the \(environment.settings.selected.title) backend.")
                    .foregroundStyle(Theme.accent)
                    .listRowBackground(Theme.panel)
            }
            AdminAccountsLinks()
            if let providers = environment.makeAIProvidersService() {
                Section("AI") {
                    NavigationLink {
                        ClaudeSettingsScreen(service: providers)
                    } label: {
                        Label("AI providers", systemImage: "sparkles")
                    }
                    .listRowBackground(Theme.panel)
                }
            }
            if let operations = environment.makeAdminOperationsService() {
                Section("Operations") {
                    NavigationLink {
                        AlertsScreen(service: operations)
                    } label: {
                        Label("Alerts", systemImage: "bell")
                    }
                    NavigationLink {
                        JobSwitchesScreen(service: operations)
                    } label: {
                        Label("Job switches", systemImage: "clock.arrow.2.circlepath")
                    }
                }
                .listRowBackground(Theme.panel)
            }
            Section("Run a job now") {
                ForEach(AdminAction.all.filter(\.isJob)) { row($0) }
            }
            Section("Checks") {
                ForEach(AdminAction.all.filter { !$0.isJob }) { row($0) }
            }
            if let error = model.promptError {
                Section("AI prompts") {
                    Text(error).foregroundStyle(Theme.negative)
                    Button("Retry") { Task { await model.loadPrompts() } }
                }
            }
            ForEach(model.promptGroups, id: \.title) { group in
                Section("AI prompts: \(group.title)") {
                    ForEach(group.prompts) { prompt in
                        Button { edited = prompt } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(prompt.title).font(.headline)
                                Text(prompt.saved ? "Edited \(prompt.updatedAt?.formatted(date: .abbreviated, time: .shortened) ?? "")"
                                     : "From the prompt file").font(.caption).foregroundStyle(Theme.muted)
                            }
                        }
                        .foregroundStyle(.primary)
                        .listRowBackground(Theme.panel)
                    }
                }
            }
        }
        .themedScroll()
        .navigationTitle("Admin")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.loadPrompts() }
        .popup(item: $edited, onDismiss: { Task { await model.loadPrompts() } }) {
            PromptEditorSheet(summary: $0, service: model.service)
        }
        .confirmPopup(confirming?.confirm ?? "", isPresented: Binding(
            get: { confirming != nil }, set: { if !$0 { confirming = nil } }), confirmTitle: "Run \(confirming?.name ?? "")") {
            if let action = confirming { Task { await model.run(action) } }
        }
    }

    private func row(_ action: AdminAction) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(action.name).font(.headline)
            Text(action.detail).font(.caption).foregroundStyle(Theme.muted)
            if let schedule = action.schedule {
                Label(schedule, systemImage: "clock").font(.caption).foregroundStyle(Theme.muted)
            }
            if model.running.contains(action.id) {
                ProgressView("Running…")
            } else {
                Button(action.isJob ? "Run" : "Check", systemImage: "play.fill") {
                    if action.confirm == nil { Task { await model.run(action) } } else { confirming = action }
                }
                .buttonStyle(.bordered)
                .foregroundStyle(Theme.text)
                .accessibilityLabel("\(action.isJob ? "Run" : "Check") \(action.name)")
            }
            if let result = model.results[action.id] {
                Label(result.succeeded ? "Succeeded" : "Failed",
                      systemImage: result.succeeded ? "checkmark.circle" : "xmark.octagon")
                    .foregroundStyle(result.succeeded ? Theme.positive : Theme.negative)
                Text(result.text).font(.caption.monospaced()).textSelection(.enabled).lineLimit(12)
            }
        }
        .listRowBackground(Theme.panel)
    }
}

#Preview {
    NavigationStack { AdminScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

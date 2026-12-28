import FolioKit
import SwiftUI

/// What went wrong with the services in the last seven days and when the last backup was made (admin only).
struct AlertsScreen: View {
    @State private var model: AdminOperationsViewModel

    init(service: any AdminOperationsServicing) {
        _model = State(initialValue: AdminOperationsViewModel(service: service))
    }

    var body: some View {
        List {
            if let error = model.error { Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panel) }
            if let latest = model.alerts {
                Section {
                    if !latest.available {
                        Label("The checks do not answer, so alerts may be missing.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Theme.negative)
                    }
                    // Stacked: the date does not fit beside the label on most phones.
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last database backup")
                        Text(latest.lastBackup?.finishedAt.formatted(date: .abbreviated, time: .shortened) ?? "—")
                            .foregroundStyle(Theme.muted)
                        if let backup = latest.lastBackup {
                            Text(Int64(backup.sizeBytes).formatted(.byteCount(style: .file))).font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if latest.unread > 0 {
                        Button("Mark all as seen", systemImage: "checkmark") { Task { await model.markAlertsSeen() } }.frame(minHeight: 44)
                    }
                }
                .listRowBackground(Theme.panel)
                if latest.alerts.isEmpty, latest.available {
                    Text("No alerts in the last 7 days.").foregroundStyle(Theme.muted).listRowBackground(Theme.panel)
                }
                ForEach(latest.alerts) { alert in
                    Section { row(alert) }.listRowBackground(Theme.panel)
                }
            } else if model.error == nil {
                ProgressView("Loading the alerts…").listRowBackground(Theme.panel)
            }
        }
        .themedScroll()
        .navigationTitle("Alerts")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.loadAlerts() }
        .refreshable { await model.loadAlerts() }
    }

    private func row(_ alert: AdminAlert) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(alert.title).font(.headline)
            HStack {
                if alert.endedAt == nil {
                    Label(alert.isCritical ? "Going on, critical" : "Going on", systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(alert.isCritical ? Theme.negative : Theme.accent)
                } else {
                    Label("Over", systemImage: "checkmark.circle").foregroundStyle(Theme.muted)
                }
                if alert.unread { Label("New", systemImage: "sparkle").foregroundStyle(Theme.primary) }
            }
            .font(.caption)
            Text("Since \(alert.startedAt.formatted(date: .abbreviated, time: .shortened))"
                 + (alert.endedAt.map { " until \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""))
                .font(.caption).foregroundStyle(Theme.muted)
            if alert.endedAt == nil, let advice = alert.advice, !advice.isEmpty { Text(advice).font(.subheadline) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A switch for each scheduled job, and how its last run went (admin only).
struct JobSwitchesScreen: View {
    @State private var model: AdminOperationsViewModel

    init(service: any AdminOperationsServicing) {
        _model = State(initialValue: AdminOperationsViewModel(service: service))
    }

    var body: some View {
        List {
            if let error = model.error { Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panel) }
            if let jobs = model.jobs {
                Section {
                    ForEach(jobs) { job in
                        Toggle(isOn: Binding(get: { job.enabled }, set: { isOn in Task { await model.setJob(job, enabled: isOn) } })) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(job.title).font(.headline)
                                Text(job.description).font(.caption).foregroundStyle(Theme.muted)
                                // Not a Label: a switch puts a label's text under its icon.
                                HStack(spacing: 4) {
                                    Image(systemName: "clock").accessibilityHidden(true)
                                    Text(job.schedule)
                                }
                                .font(.caption).foregroundStyle(Theme.muted)
                                Text(lastRun(job)).font(.caption).foregroundStyle(job.lastRunOk == false ? Theme.negative : Theme.muted)
                            }
                        }
                        .disabled(model.isSaving)
                    }
                } footer: {
                    Text("A job runs by its schedule only while its switch is on. Running it by hand works either way.")
                }
                .listRowBackground(Theme.panel)
            } else if model.error == nil {
                ProgressView("Loading the jobs…").listRowBackground(Theme.panel)
            }
        }
        .themedScroll()
        .navigationTitle("Job switches")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.loadJobs() }
        .refreshable { await model.loadJobs() }
    }

    private func lastRun(_ job: ScheduledJob) -> String {
        guard let date = job.lastRunAt else { return "Has not run by its schedule yet." }
        let result = job.lastRunOk.map { $0 ? ", succeeded" : ", failed" } ?? ""
        return "Last run \(date.formatted(date: .abbreviated, time: .shortened))\(result)"
    }
}

/// The free AI providers' switches and how much of their daily limits is used (part of the AI providers screen).
struct AIUsageSections: View {
    @State private var model: AdminOperationsViewModel

    init(service: any AdminOperationsServicing) {
        _model = State(initialValue: AdminOperationsViewModel(service: service))
    }

    var body: some View {
        Section {
            if let error = model.error { Text(error).foregroundStyle(Theme.negative) }
            ForEach((model.providers ?? []).filter { !$0.paid }) { provider in
                Toggle(isOn: Binding(get: { provider.enabled },
                                     set: { isOn in Task { await model.setProvider(provider, enabled: isOn) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name).font(.headline)
                        if !provider.configured { Text("No API key is set.").font(.caption).foregroundStyle(Theme.negative) }
                    }
                }
                .frame(minHeight: 44)
                .disabled(model.isSaving)
            }
            if model.providers == nil, model.error == nil { ProgressView() }
        } header: {
            Text("Providers")
        } footer: {
            Text("A provider that is off is not asked for new analyses.")
        }
        .listRowBackground(Theme.panel)
        .task { if model.providers == nil { await model.loadProviders() } }
        ForEach(model.usage?.providers ?? []) { provider in
            Section("Used today: \(AIUsageSections.name(provider.provider))") {
                if let limit = provider.appLimit {
                    LabeledContent("This app, last 24 hours", value: "\(provider.appRequests.formatted()) of \(limit.formatted())")
                }
                if provider.models.isEmpty { Text("No requests today.").foregroundStyle(Theme.muted) }
                ForEach(provider.models) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.model).font(.subheadline)
                        Text(item.summary).font(.caption).foregroundStyle(Theme.muted)
                        if item.limitReachedAt != nil {
                            Label("Daily limit used up", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.negative)
                        }
                    }
                }
            }
            .listRowBackground(Theme.panel)
        }
    }

    private static func name(_ provider: String) -> String { provider.prefix(1).uppercased() + provider.dropFirst().lowercased() }
}

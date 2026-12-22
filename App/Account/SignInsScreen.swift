import FolioKit
import SwiftUI

/// The places the person is signed in, with a way to end one (never the one in use).
struct SignInsScreen: View {
    @State private var model: SignInsViewModel

    init(service: any ProfileServicing) {
        _model = State(initialValue: SignInsViewModel(loader: { try await service.signIns() }, ender: { try await service.endSignIn($0) }))
    }

    var body: some View {
        SignInsList(model: model, title: "Where I am signed in",
                    note: "Ending a sign-in signs that device out within a few minutes. Changing your password signs out every other one.")
    }
}

/// Everyone's active sign-ins (admin).
struct AdminSignInsScreen: View {
    @State private var model: SignInsViewModel

    init(service: any AdminAccountsServicing) {
        _model = State(initialValue: SignInsViewModel(loader: { try await service.signIns() }, ender: { try await service.endSignIn($0) }))
    }

    var body: some View {
        SignInsList(model: model, title: "Active sign-ins", note: "Ending a sign-in signs that device out.", showsAccount: true)
    }
}

private struct SignInsList: View {
    @Bindable var model: SignInsViewModel
    let title: String
    let note: String
    var showsAccount = false
    @State private var ending: SignInInfo?

    var body: some View {
        List {
            if let error = model.error { Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panel) }
            Section {
                ForEach(model.signIns) { signIn in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(Self.device(signIn.userAgent)).font(.headline)
                            if signIn.current { Text("This device").font(.caption).foregroundStyle(Theme.positive) }
                        }
                        if showsAccount, let account = signIn.accountId { Text("Account \(account)").font(.caption).foregroundStyle(Theme.muted) }
                        if let last = signIn.lastActiveAt {
                            Text("Last active \(last.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(Theme.muted)
                        }
                        if let ip = signIn.ipAddress { Text(ip).font(.caption).foregroundStyle(Theme.muted) }
                        if !signIn.current {
                            Button("End this sign-in", role: .destructive) { ending = signIn }
                                .frame(minHeight: 44)
                                .accessibilityLabel("End the sign-in on \(Self.device(signIn.userAgent))")
                        }
                    }
                    .accessibilityElement(children: .contain)
                }
                if model.signIns.isEmpty && !model.isLoading { Text("No active sign-ins.").foregroundStyle(Theme.muted) }
            } footer: {
                Text(note)
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if model.isLoading && model.signIns.isEmpty { ProgressView() } }
        .refreshable { await model.load() }
        .task { await model.load() }
        .confirmPopup("End this sign-in?", message: "The device is signed out.", isPresented: Binding(
            get: { ending != nil }, set: { if !$0 { ending = nil } }), confirmTitle: "End sign-in", role: .destructive) {
            if let signIn = ending { Task { await model.end(signIn) } }
        }
    }

    /// A short name for the browser or app that signed in.
    static func device(_ agent: String?) -> String {
        guard let agent, !agent.isEmpty else { return "Unknown device" }
        for name in ["Folio Pro", "Edg", "Chrome", "Firefox", "Safari"] where agent.contains(name) {
            return name == "Edg" ? "Edge" : name
        }
        return String(agent.prefix(40))
    }
}

/// The person's own sign-in activity, newest first.
struct MyActivityScreen: View {
    @State private var model: ActivityListModel

    init(service: any ProfileServicing) {
        _model = State(initialValue: ActivityListModel { page, size in try await service.activity(page: page, size: size) })
    }

    var body: some View {
        ActivityList(model: model, title: "My recent activity")
    }
}

/// Everyone's sign-in activity (admin).
struct AdminActivityScreen: View {
    @State private var model: ActivityListModel

    init(service: any AdminAccountsServicing) {
        _model = State(initialValue: ActivityListModel { page, size in try await service.activity(page: page, size: size, accountID: nil) })
    }

    var body: some View {
        ActivityList(model: model, title: "Sign-in activity", showsAccount: true)
    }
}

struct ActivityList: View {
    @Bindable var model: ActivityListModel
    let title: String
    var showsAccount = false

    var body: some View {
        List {
            if let error = model.error {
                Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panel)
            }
            Section {
                ForEach(model.lines) { line in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.title).font(.headline)
                        if let detail = line.detail, !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Theme.muted) }
                        HStack {
                            if let when = line.occurredAt { Text(when.formatted(date: .abbreviated, time: .shortened)) }
                            if showsAccount, let account = line.accountId { Text("· account \(account)") }
                            if let ip = line.ipAddress { Text("· \(ip)") }
                        }
                        .font(.caption).foregroundStyle(Theme.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
                if model.hasMore {
                    Button(model.isLoading ? "Loading…" : "Show more") { Task { await model.loadMore() } }
                        .frame(minHeight: 44).disabled(model.isLoading)
                }
                if model.lines.isEmpty && !model.isLoading && model.error == nil {
                    Text("No activity yet.").foregroundStyle(Theme.muted)
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if model.isLoading && model.lines.isEmpty { ProgressView() } }
        .refreshable { await model.reload() }
        .task { if model.lines.isEmpty { await model.reload() } }
    }
}

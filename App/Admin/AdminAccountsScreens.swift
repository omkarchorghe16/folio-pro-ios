import FolioKit
import SwiftUI

/// The admin's account tools, one link each: the people who registered, the admin accounts, sign-in activity and active
/// sign-ins, page access by role, and the website details.
struct AdminAccountsLinks: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeAdminAccountsService() {
            Section("Accounts") {
                link("People and recovery", "person.2", PeopleScreen(service: service))
                link("Admin accounts", "person.badge.key", AdminAdminsScreen(service: service))
                link("Sign-in activity", "list.bullet.rectangle", AdminActivityScreen(service: service))
                link("Active sign-ins", "iphone.and.arrow.forward", AdminSignInsScreen(service: service))
            }
            Section("Website") {
                link("Page access by role", "switch.2", PageAccessScreen(service: service))
                if let site = environment.makeSiteService() {
                    link("Website details", "building.2", SiteEditorScreen(service: site))
                }
            }
        }
    }

    private func link(_ title: String, _ icon: String, _ screen: some View) -> some View {
        NavigationLink {
            screen
        } label: {
            Label(title, systemImage: icon)
        }
        .listRowBackground(Theme.panel)
    }
}

// MARK: People

struct PeopleScreen: View {
    @State private var model: AdminPeopleViewModel
    @State private var unlocking: AdminPerson?
    @State private var issuing: AdminPerson?
    @State private var deleting: AdminPerson?

    init(service: any AdminAccountsServicing) {
        _model = State(initialValue: AdminPeopleViewModel(service: service))
    }

    var body: some View {
        List {
            if let error = model.error { Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panel) }
            if let notice = model.notice { Text(notice).foregroundStyle(Theme.positive).listRowBackground(Theme.panel) }
            Section {
                ForEach(model.people) { person in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(person.fullName).font(.headline)
                        Text(person.email).font(.subheadline).foregroundStyle(Theme.muted)
                        flags(person)
                        HStack {
                            if person.locked { Button("Unlock") { unlocking = person } }
                            Button("Temporary password") { issuing = person }
                            Spacer()
                            Button("Delete", role: .destructive) { deleting = person }
                        }
                        .font(.subheadline)
                        .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .contain)
                }
                if model.hasMore {
                    Button(model.isLoading ? "Loading…" : "Show more") { Task { await model.loadMore() } }
                        .frame(minHeight: 44).disabled(model.isLoading)
                }
                if model.people.isEmpty && !model.isLoading && model.error == nil {
                    Text(model.search.isEmpty ? "Nobody has registered yet." : "Nobody matches.").foregroundStyle(Theme.muted)
                }
            } header: {
                Text("\(model.total) \(model.total == 1 ? "person" : "people"), newest first")
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .searchable(text: $model.search, prompt: "Name or email")
        .navigationTitle("People and recovery")
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if model.isLoading && model.people.isEmpty { ProgressView() } }
        .refreshable { await model.reload() }
        // Loads at once, and again a moment after the search text stops changing (the service searches every page).
        .task(id: model.search) {
            if !model.search.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
            if !Task.isCancelled { await model.reload() }
        }
        .confirmPopup("Unlock \(unlocking?.fullName ?? "this person")?", message: "They can try to sign in again at once.",
                      isPresented: flag($unlocking), confirmTitle: "Unlock") {
            if let person = unlocking { Task { await model.unlock(person) } }
        }
        .confirmPopup("Give \(issuing?.fullName ?? "this person") a temporary password?",
                      message: "A 12-character password is shown once. They are signed out everywhere and must choose their own next time.",
                      isPresented: flag($issuing), confirmTitle: "Make password") {
            if let person = issuing { Task { await model.issueTemporaryPassword(person) } }
        }
        .confirmPopup("Delete \(deleting?.fullName ?? "this account")?",
                      message: "Every sign-in ends and the email address is free again. Nothing is erased.",
                      isPresented: flag($deleting), confirmTitle: "Delete account", role: .destructive) {
            if let person = deleting { Task { await model.delete(person) } }
        }
        .popup(isPresented: Binding(get: { model.temporaryPassword != nil }, set: { if !$0 { model.dismissTemporaryPassword() } }),
               size: .small) {
            TemporaryPasswordPopup(model: model)
        }
    }

    private func flag(_ person: Binding<AdminPerson?>) -> Binding<Bool> {
        Binding(get: { person.wrappedValue != nil }, set: { if !$0 { person.wrappedValue = nil } })
    }

    @ViewBuilder private func flags(_ person: AdminPerson) -> some View {
        HStack(spacing: 8) {
            tag(person.statusTitle, person.statusTitle == "Active" ? Theme.positive : (person.locked ? Theme.negative : Theme.accent))
            if !person.hasRecoveryCode { tag("No recovery code", Theme.accent) }
            if person.mustChangePassword { tag("Temporary password waiting", Theme.accent) }
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .overlay(Capsule().stroke(color))
    }
}

private struct TemporaryPasswordPopup: View {
    let model: AdminPeopleViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame("Temporary password", message: "Shown only now. Give it to \(model.temporaryPassword?.person.fullName ?? "the person") in person or by a safe channel.") {
            Text(model.temporaryPassword?.password ?? "")
                .font(.title3.monospaced()).textSelection(.enabled)
                .padding(12).frame(maxWidth: .infinity).background(Theme.panelRaised)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } footer: {
            Button("Copy") { UIPasteboard.general.string = model.temporaryPassword?.password }.buttonStyle(.popupSecondary)
            Button("Done") {
                model.dismissTemporaryPassword()
                dismissPopup(dismiss)
            }
            .buttonStyle(.popupPrimary)
        }
    }
}

// MARK: Admin accounts

struct AdminAdminsScreen: View {
    @State private var model: AdminAdminsViewModel
    @State private var adding = false
    @State private var settingPassword: AdminAccountInfo?
    @State private var switchingOff: AdminAccountInfo?
    @State private var editing: AdminAccountInfo?

    init(service: any AdminAccountsServicing) {
        _model = State(initialValue: AdminAdminsViewModel(service: service))
    }

    var body: some View {
        List {
            if let error = model.error { Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panel) }
            if let notice = model.notice { Text(notice).foregroundStyle(Theme.positive).listRowBackground(Theme.panel) }
            Section {
                ForEach(model.admins) { admin in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(admin.fullName).font(.headline)
                        Text("\(admin.username) · \(admin.email)").font(.subheadline).foregroundStyle(Theme.muted)
                        if !admin.isActive { Text("Switched off").font(.caption.weight(.semibold)).foregroundStyle(Theme.negative) }
                        HStack {
                            Button("Send invitation again") { Task { await model.resendInvite(admin) } }
                            Button("Edit") { editing = admin }
                            Button("Set password") { settingPassword = admin }
                            Button(admin.isActive ? "Switch off" : "Switch on") {
                                if admin.isActive { switchingOff = admin } else { Task { await model.setEnabled(admin, true) } }
                            }
                        }
                        .font(.subheadline).buttonStyle(.bordered)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .contain)
                }
                if model.admins.isEmpty && !model.isLoading { Text("No admin accounts.").foregroundStyle(Theme.muted) }
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .navigationTitle("Admin accounts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Add an admin", systemImage: "plus") { adding = true } } }
        .overlay { if model.isLoading && model.admins.isEmpty { ProgressView() } }
        .refreshable { await model.load() }
        .task { await model.load() }
        .popup(isPresented: $adding) { AddAdminPopup(model: model) }
        .popup(item: $editing) { AddAdminPopup(model: model, editing: $0) }
        .popup(item: $settingPassword, size: .small) { SetAdminPasswordPopup(model: model, admin: $0) }
        .confirmPopup("Switch off \(switchingOff?.fullName ?? "this admin")?",
                      message: "The account is kept, but it cannot sign in and every sign-in of it ends. You can switch it on again.",
                      isPresented: Binding(get: { switchingOff != nil }, set: { if !$0 { switchingOff = nil } }),
                      confirmTitle: "Switch off", role: .destructive) {
            if let admin = switchingOff { Task { await model.setEnabled(admin, false) } }
        }
    }
}

private struct AddAdminPopup: View {
    let model: AdminAdminsViewModel
    /// Set to change this admin instead of adding one.
    var editing: AdminAccountInfo?
    @State private var admin: NewAdmin
    @State private var problems: [String: String] = [:]
    @Environment(\.dismiss) private var dismiss

    init(model: AdminAdminsViewModel, editing: AdminAccountInfo? = nil) {
        self.model = model
        self.editing = editing
        _admin = State(initialValue: editing.map {
            NewAdmin(username: $0.username, firstName: $0.firstName, lastName: $0.lastName, email: $0.email)
        } ?? NewAdmin(username: "", firstName: "", lastName: "", email: ""))
    }

    var body: some View {
        PopupFrame(editing == nil ? "Add an admin" : "Edit \(editing?.username ?? "admin")",
                   message: editing == nil
                       ? "We email them their username and a link, valid 24 hours, to choose their own password. No password is sent or shown. All four boxes are required (*)."
                       : "The new username works from the next sign in; the password stays. All four boxes are required (*).") {
            Form {
                Section {
                    field("Username (used to sign in) *", "username", $admin.username, capitalization: false)
                    field("First name *", "firstName", $admin.firstName)
                    field("Last name *", "lastName", $admin.lastName)
                    field("Email *", "email", $admin.email, capitalization: false, keyboard: .emailAddress)
                } footer: {
                    if let error = model.error { Text(error).foregroundStyle(Theme.negative) }
                }
                .listRowBackground(Theme.panelRaised)
            }
            .popupScroll()
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button(editing == nil ? "Add admin" : "Save changes") {
                problems = AdminAdminsViewModel.problems(for: admin)
                guard problems.isEmpty else { return }
                Task {
                    let saved: Bool
                    if let editing { saved = await model.update(editing, to: admin) } else { saved = await model.add(admin) }
                    if saved { dismissPopup(dismiss) }
                }
            }
            .buttonStyle(.popupPrimary)
        }
    }

    private func field(_ title: String, _ key: String, _ text: Binding<String>, capitalization: Bool = true,
                       keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField(title, text: text)
                .textInputAutocapitalization(capitalization ? .words : .never)
                .autocorrectionDisabled().keyboardType(keyboard).frame(minHeight: 44)
            if let message = problems[key] { Text(message).font(.footnote).foregroundStyle(Theme.negative) }
        }
    }
}

private struct SetAdminPasswordPopup: View {
    let model: AdminAdminsViewModel
    let admin: AdminAccountInfo
    @State private var password = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame("Set a password for \(admin.fullName)", message: "8 to 72 characters, with a letter and a digit. They are signed out everywhere.") {
            VStack(alignment: .leading, spacing: 8) {
                PasswordField(title: "New password", text: $password, contentType: .newPassword)
                if let error = model.error { Text(error).font(.footnote).foregroundStyle(Theme.negative) }
            }
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button("Set password") {
                Task { if await model.setPassword(admin, to: password) { dismissPopup(dismiss) } }
            }
            .buttonStyle(.popupPrimary)
        }
    }
}

// MARK: Page access

struct PageAccessScreen: View {
    @State private var model: PageAccessViewModel

    init(service: any AdminAccountsServicing) {
        _model = State(initialValue: PageAccessViewModel(service: service))
    }

    var body: some View {
        List {
            if let error = model.error { Text(error).foregroundStyle(Theme.negative).listRowBackground(Theme.panel) }
            if let notice = model.notice { Text(notice).foregroundStyle(Theme.positive).listRowBackground(Theme.panel) }
            ForEach(model.pages) { page in
                Section(page.label) {
                    ForEach(AccessRole.allCases) { role in
                        VStack(alignment: .leading, spacing: 2) {
                            Toggle(role.title + " can open it", isOn: Binding(
                                get: { page.isOpen(role) }, set: { model.setOpen($0, page: page.key, role: role) }))
                            ForEach(page.markets) { market in
                                Toggle("\(role.title): \(market.title)", isOn: Binding(
                                    get: { page.allows(market, for: role) },
                                    set: { model.set($0, market: market, page: page.key, role: role) }))
                                .padding(.leading, 16).font(.subheadline)
                                .disabled(!page.isOpen(role))
                            }
                        }
                    }
                }
                .listRowBackground(Theme.panel)
            }
            if model.pages.isEmpty && !model.isLoading { Text("No pages.").foregroundStyle(Theme.muted).listRowBackground(Theme.panel) }
        }
        .themedScroll()
        .navigationTitle("Page access")
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if model.isLoading && model.pages.isEmpty { ProgressView() } }
        .safeAreaInset(edge: .bottom) {
            if model.hasChanges {
                HStack(spacing: 8) {
                    Text("\(model.changes.count) unsaved \(model.changes.count == 1 ? "change" : "changes")").font(.footnote)
                    Spacer()
                    Button("Discard") { model.discard() }.buttonStyle(.popupSecondary)
                    Button(model.isSaving ? "Saving…" : "Submit") { Task { await model.submit() } }
                        .buttonStyle(.popupPrimary).disabled(model.isSaving)
                }
                .padding(12).background(Theme.panelRaised)
            }
        }
        .refreshable { await model.load() }
        .task { if model.pages.isEmpty { await model.load() } }
    }
}

// MARK: Website details

struct SiteEditorScreen: View {
    @State private var model: SiteEditorViewModel

    init(service: any SiteServicing) {
        _model = State(initialValue: SiteEditorViewModel(service: service))
    }

    var body: some View {
        Form {
            if let error = model.error { Section { Text(error).foregroundStyle(Theme.negative) }.listRowBackground(Theme.panel) }
            Section {
                row("Company name", $model.draft.legalName)
                row("Registration number", $model.draft.registration)
                row("Phone", $model.draft.phone, keyboard: .phonePad)
                row("Email", $model.draft.email, keyboard: .emailAddress)
                row("Address", $model.draft.address)
                row("Website", $model.draft.website, keyboard: .URL)
            } header: {
                Text("Company")
            } footer: {
                Text("Shown on the About page. A detail left empty is hidden.")
            }
            .listRowBackground(Theme.panel)
            Section {
                row("Android app link", $model.draft.androidUrl, keyboard: .URL)
                row("iPhone app link", $model.draft.iosUrl, keyboard: .URL)
            } header: {
                Text("App stores")
            } footer: {
                Text("Each link is drawn as a QR code on the web About page.")
            }
            .listRowBackground(Theme.panel)
            Section {
                Toggle("Registration is open", isOn: $model.draft.registrationOpen).frame(minHeight: 44)
            } footer: {
                Text("Closed, nobody new can register. People who have an account can still sign in.")
            }
            .listRowBackground(Theme.panel)
            if let message = model.message { Section { Text(message).foregroundStyle(Theme.positive) }.listRowBackground(Theme.panel) }
            Section {
                Button(model.isSaving ? "Saving…" : "Save details") { Task { await model.save() } }
                    .disabled(!model.hasChanges || model.isSaving)
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Website details")
        .navigationBarTitleDisplayMode(.inline)
        .task { if !model.isLoaded { await model.load() } }
    }

    private func row(_ title: String, _ text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        LabeledContent(title) {
            TextField(title, text: text).multilineTextAlignment(.trailing)
                .textInputAutocapitalization(keyboard == .default ? .sentences : .never)
                .autocorrectionDisabled().keyboardType(keyboard)
        }
        .frame(minHeight: 44)
    }
}

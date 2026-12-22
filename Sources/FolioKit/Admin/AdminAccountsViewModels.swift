import Foundation
import Observation

/// Everyone who registered, newest first, with who is locked or has no recovery code, and the admin's four actions on a person.
@MainActor @Observable
public final class AdminPeopleViewModel {
    public private(set) var people: [AdminPerson] = []
    public private(set) var total = 0
    public private(set) var isLoading = false
    public private(set) var hasMore = false
    public private(set) var error: String?
    public private(set) var notice: String?
    /// A temporary password, shown once until the admin closes it.
    public private(set) var temporaryPassword: (person: AdminPerson, password: String)?
    public var search = ""
    private var page = 0
    private let size = 25
    private let service: any AdminAccountsServicing

    public init(service: any AdminAccountsServicing) {
        self.service = service
    }

    /// Starts again from the first page for the current search text; the service searches every page by name or email.
    public func reload() async {
        page = 0
        people = []
        await loadMore()
    }

    public func loadMore() async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        let asked = search
        do {
            let answer = try await service.people(page: page, size: size, search: asked)
            // The search changed while this page was on its way: the next reload brings the right people.
            guard asked == search else { return }
            people += answer.accounts
            total = answer.total
            hasMore = answer.hasMore
            page += 1
        } catch is CancellationError {
            return
        } catch {
            self.error = "The people could not be loaded. " + userMessage(error)
        }
    }

    public func unlock(_ person: AdminPerson) async {
        await act("The sign in could not be opened. ") {
            let wasLocked = try await self.service.unlock(person.id)
            self.notice = wasLocked ? "\(person.fullName) can sign in again." : "\(person.fullName) was not locked."
            self.replace(person.id) { _ in AdminPerson(copying: person, locked: false) }
        }
    }

    public func issueTemporaryPassword(_ person: AdminPerson) async {
        await act("The temporary password could not be made. ") {
            let password = try await self.service.temporaryPassword(for: person.id)
            self.temporaryPassword = (person, password)
            self.replace(person.id) { _ in AdminPerson(copying: person, mustChangePassword: true) }
        }
    }

    public func dismissTemporaryPassword() { temporaryPassword = nil }

    public func delete(_ person: AdminPerson) async {
        await act("The account could not be deleted. ") {
            try await self.service.delete(person.id)
            self.people.removeAll { $0.id == person.id }
            self.total = max(0, self.total - 1)
            self.notice = "\(person.fullName) was deleted."
        }
    }

    private func replace(_ id: Int, with make: (AdminPerson) -> AdminPerson) {
        if let index = people.firstIndex(where: { $0.id == id }) { people[index] = make(people[index]) }
    }

    private func act(_ failure: String, _ work: () async throws -> Void) async {
        error = nil
        notice = nil
        do {
            try await work()
        } catch is CancellationError {
            return
        } catch {
            self.error = failure + userMessage(error)
        }
    }
}

extension AdminPerson {
    init(copying person: AdminPerson, locked: Bool? = nil, mustChangePassword: Bool? = nil) {
        self.init(
            id: person.id, firstName: person.firstName, lastName: person.lastName, email: person.email,
            countryCode: person.countryCode, status: person.status, createdAt: person.createdAt, role: person.role,
            locked: locked ?? person.locked, hasRecoveryCode: person.hasRecoveryCode,
            mustChangePassword: mustChangePassword ?? person.mustChangePassword)
    }
}

/// The admin accounts: list, add (an email invitation follows), send the invitation again, set a password.
@MainActor @Observable
public final class AdminAdminsViewModel {
    public private(set) var admins: [AdminAccountInfo] = []
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var notice: String?
    private let service: any AdminAccountsServicing

    public init(service: any AdminAccountsServicing) {
        self.service = service
    }

    public func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            admins = try await service.admins()
        } catch is CancellationError {
            return
        } catch {
            self.error = "The admins could not be loaded. " + userMessage(error)
        }
    }

    /// Problems with a new admin's answers, before anything is sent.
    public static func problems(for admin: NewAdmin) -> [String: String] {
        var found: [String: String] = [:]
        if admin.username.trimmingCharacters(in: .whitespaces).count < 3 { found["username"] = "Use at least 3 characters." }
        if admin.firstName.trimmingCharacters(in: .whitespaces).isEmpty { found["firstName"] = "Enter a first name." }
        if admin.lastName.trimmingCharacters(in: .whitespaces).isEmpty { found["lastName"] = "Enter a last name." }
        if !PasswordRules.isEmail(admin.email) { found["email"] = "Enter a valid email address." }
        return found
    }

    /// True when the admin was added; the service refuses a name or email already in use and says which.
    public func add(_ admin: NewAdmin) async -> Bool {
        error = nil
        notice = nil
        do {
            let added = try await service.addAdmin(admin)
            admins.append(added)
            notice = "\(added.fullName) was added. An email with a link to choose a password is on its way."
            return true
        } catch is CancellationError {
            return false
        } catch {
            self.error = "The admin could not be added. " + userMessage(error)
            return false
        }
    }

    public func resendInvite(_ admin: AdminAccountInfo) async {
        error = nil
        notice = nil
        do {
            try await service.resendInvite(admin.id)
            notice = "A new invitation was sent to \(admin.email)."
        } catch is CancellationError {
            return
        } catch {
            self.error = "The invitation could not be sent. " + userMessage(error)
        }
    }

    /// Switches an admin off (the service ends every sign-in of it) or back on. It refuses your own account and the last active
    /// admin, and says so.
    public func setEnabled(_ admin: AdminAccountInfo, _ enabled: Bool) async {
        error = nil
        notice = nil
        do {
            let changed = try await service.setAdmin(admin.id, enabled: enabled)
            if let index = admins.firstIndex(where: { $0.id == changed.id }) { admins[index] = changed }
            notice = enabled ? "\(admin.fullName) can sign in again." : "\(admin.fullName) is switched off and signed out everywhere."
        } catch is CancellationError {
            return
        } catch {
            self.error = (enabled ? "The admin could not be switched on. " : "The admin could not be switched off. ") + userMessage(error)
        }
    }

    /// True when the details were saved. The same four answers as a new admin, all required.
    public func update(_ admin: AdminAccountInfo, to details: NewAdmin) async -> Bool {
        error = nil
        notice = nil
        do {
            let changed = try await service.updateAdmin(admin.id, to: details)
            if let index = admins.firstIndex(where: { $0.id == changed.id }) { admins[index] = changed }
            notice = "The details of \(changed.fullName) were saved."
            return true
        } catch is CancellationError {
            return false
        } catch {
            self.error = "The details could not be saved. " + userMessage(error)
            return false
        }
    }

    /// True when the password was set (it must pass the password rules, which the service also checks).
    public func setPassword(_ admin: AdminAccountInfo, to password: String) async -> Bool {
        error = nil
        notice = nil
        if let problem = PasswordRules.problem(for: password) {
            error = problem
            return false
        }
        do {
            try await service.setAdminPassword(admin.id, to: password)
            notice = "The password of \(admin.fullName) was changed."
            return true
        } catch is CancellationError {
            return false
        } catch {
            self.error = "The password could not be changed. " + userMessage(error)
            return false
        }
    }
}

/// Page access by role: the admin ticks switches on screen and Submit sends only the ones that changed, all or none.
@MainActor @Observable
public final class PageAccessViewModel {
    public private(set) var pages: [PageAccess] = []
    private var saved: [PageAccess] = []
    public private(set) var isLoading = false
    public private(set) var isSaving = false
    public private(set) var error: String?
    public private(set) var notice: String?
    private let service: any AdminAccountsServicing

    public init(service: any AdminAccountsServicing) {
        self.service = service
    }

    public func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            saved = try await service.access()
            pages = saved
        } catch is CancellationError {
            return
        } catch {
            self.error = "The page access could not be loaded. " + userMessage(error)
        }
    }

    public func setOpen(_ open: Bool, page key: String, role: AccessRole) {
        edit(key) { $0.access[role.rawValue] = open }
    }

    public func set(_ on: Bool, market: AccessMarket, page key: String, role: AccessRole) {
        edit(key) { $0.marketAccess[market.rawValue, default: [:]][role.rawValue] = on }
    }

    private func edit(_ key: String, _ change: (inout PageAccess) -> Void) {
        guard let index = pages.firstIndex(where: { $0.key == key }) else { return }
        change(&pages[index])
        notice = nil
    }

    /// The switches that differ from what is saved, each as one page, one role and only what changed.
    public var changes: [AccessChange] {
        var found: [AccessChange] = []
        for page in pages {
            guard let before = saved.first(where: { $0.key == page.key }) else { continue }
            for role in AccessRole.allCases {
                var change = AccessChange(key: page.key, role: role)
                if page.isOpen(role) != before.isOpen(role) { change.isEnabled = page.isOpen(role) }
                if page.markets.contains(.us), page.allows(.us, for: role) != before.allows(.us, for: role) {
                    change.usEnabled = page.allows(.us, for: role)
                }
                if page.markets.contains(.india), page.allows(.india, for: role) != before.allows(.india, for: role) {
                    change.indiaEnabled = page.allows(.india, for: role)
                }
                if change.isEnabled != nil || change.usEnabled != nil || change.indiaEnabled != nil { found.append(change) }
            }
        }
        return found
    }

    public var hasChanges: Bool { !changes.isEmpty }

    public func discard() {
        pages = saved
        notice = nil
    }

    public func submit() async {
        let wanted = changes
        guard !wanted.isEmpty, !isSaving else { return }
        isSaving = true
        error = nil
        notice = nil
        defer { isSaving = false }
        do {
            saved = try await service.saveAccess(wanted)
            pages = saved
            notice = "Saved. People see the change within about half a minute."
        } catch is CancellationError {
            return
        } catch {
            self.error = "The access could not be saved. " + userMessage(error)
        }
    }
}

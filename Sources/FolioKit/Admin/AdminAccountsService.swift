import Foundation

/// One person in the admin's list: no income, address or targets.
public struct AdminPerson: Decodable, Equatable, Sendable, Identifiable {
    public let id: Int
    public let firstName: String
    public let lastName: String
    public let email: String
    public let countryCode: String?
    public let status: String
    public let createdAt: Date?
    public let role: AccountRole?
    /// Too many wrong passwords or recovery codes lock the sign in for a while.
    public let locked: Bool
    /// False for an account made before recovery codes: the person cannot reset the password alone.
    public let hasRecoveryCode: Bool
    /// A temporary password is still waiting to be replaced.
    public let mustChangePassword: Bool

    public init(
        id: Int, firstName: String, lastName: String, email: String, countryCode: String? = nil, status: String = "ACTIVE",
        createdAt: Date? = nil, role: AccountRole? = .user, locked: Bool = false, hasRecoveryCode: Bool = true,
        mustChangePassword: Bool = false
    ) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.countryCode = countryCode
        self.status = status
        self.createdAt = createdAt
        self.role = role
        self.locked = locked
        self.hasRecoveryCode = hasRecoveryCode
        self.mustChangePassword = mustChangePassword
    }

    public var fullName: String { "\(firstName) \(lastName)" }

    /// The one status of the account: Deleted, Switched off, Locked (too many wrong passwords) or Active.
    public var statusTitle: String {
        if status == "DELETED" { return "Deleted" }
        if status == "DISABLED" { return "Switched off" }
        return locked ? "Locked" : "Active"
    }
}

public struct AdminPeoplePage: Decodable, Equatable, Sendable {
    public let accounts: [AdminPerson]
    public let page: Int
    public let size: Int
    public let total: Int

    public init(accounts: [AdminPerson], page: Int = 0, size: Int = 20, total: Int? = nil) {
        self.accounts = accounts
        self.page = page
        self.size = size
        self.total = total ?? accounts.count
    }

    public var hasMore: Bool { (page + 1) * size < total }
}

/// An admin account as the admin list shows it.
public struct AdminAccountInfo: Decodable, Equatable, Sendable, Identifiable {
    public let id: Int
    public let username: String
    public let firstName: String
    public let lastName: String
    public let email: String
    public let status: String
    public let createdAt: Date?

    public var isActive: Bool { status == "ACTIVE" }

    public init(id: Int, username: String, firstName: String, lastName: String, email: String, status: String = "ACTIVE", createdAt: Date? = nil) {
        self.id = id
        self.username = username
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.status = status
        self.createdAt = createdAt
    }

    public var fullName: String { "\(firstName) \(lastName)" }
}

public struct NewAdmin: Encodable, Equatable, Sendable {
    public var username: String
    public var firstName: String
    public var lastName: String
    public var email: String

    public init(username: String, firstName: String, lastName: String, email: String) {
        self.username = username
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
    }
}

/// The two roles an admin gives page access to, in the order of the matrix columns.
public enum AccessRole: String, CaseIterable, Codable, Sendable, Identifiable {
    case admin = "ADMIN", user = "USER"

    public var id: String { rawValue }
    public var title: String { self == .admin ? "Admins" : "Users" }
}

public enum AccessMarket: String, CaseIterable, Codable, Sendable, Identifiable {
    case us = "US", india = "INDIA"

    public var id: String { rawValue }
    public var title: String { self == .us ? "US" : "India" }
}

/// One page of the web app with whether each role may open it, and use each of its markets.
public struct PageAccess: Decodable, Equatable, Sendable, Identifiable {
    public let key: String
    public let label: String
    public var access: [String: Bool]
    /// The markets the page has; empty for a page without US or India data.
    public let markets: [AccessMarket]
    public var marketAccess: [String: [String: Bool]]

    public var id: String { key }

    public init(key: String, label: String, access: [String: Bool], markets: [AccessMarket] = [], marketAccess: [String: [String: Bool]] = [:]) {
        self.key = key
        self.label = label
        self.access = access
        self.markets = markets
        self.marketAccess = marketAccess
    }

    private enum Keys: String, CodingKey { case key, label, access, markets, marketAccess }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        key = try c.decode(String.self, forKey: .key)
        label = try c.decode(String.self, forKey: .label)
        access = try c.decodeIfPresent([String: Bool].self, forKey: .access) ?? [:]
        markets = (try c.decodeIfPresent([String].self, forKey: .markets) ?? []).compactMap(AccessMarket.init(rawValue:))
        marketAccess = try c.decodeIfPresent([String: [String: Bool]].self, forKey: .marketAccess) ?? [:]
    }

    public func isOpen(_ role: AccessRole) -> Bool { access[role.rawValue] ?? true }
    public func allows(_ market: AccessMarket, for role: AccessRole) -> Bool { marketAccess[market.rawValue]?[role.rawValue] ?? true }
}

/// The switches one role has changed on one page; a switch left nil keeps its value.
public struct AccessChange: Encodable, Equatable, Sendable {
    public let key: String
    public let role: AccessRole
    public var isEnabled: Bool?
    public var usEnabled: Bool?
    public var indiaEnabled: Bool?

    public init(key: String, role: AccessRole, isEnabled: Bool? = nil, usEnabled: Bool? = nil, indiaEnabled: Bool? = nil) {
        self.key = key
        self.role = role
        self.isEnabled = isEnabled
        self.usEnabled = usEnabled
        self.indiaEnabled = indiaEnabled
    }
}

/// The admin calls of folio-accounts-api: people, admin accounts, sign-ins, activity and page access. Every call needs the admin token.
public protocol AdminAccountsServicing: Sendable {
    /// One page, newest first; with `search`, only the people whose email or name contains it (the service searches every page).
    func people(page: Int, size: Int, search: String) async throws -> AdminPeoplePage
    /// Answers whether anything was locked.
    func unlock(_ accountID: Int) async throws -> Bool
    /// Answers the temporary password, shown only now.
    func temporaryPassword(for accountID: Int) async throws -> String
    func delete(_ accountID: Int) async throws
    func admins() async throws -> [AdminAccountInfo]
    func addAdmin(_ admin: NewAdmin) async throws -> AdminAccountInfo
    func resendInvite(_ adminID: Int) async throws
    /// Changes an admin's username, name and email (all required); the service refuses a username or email another account has.
    func updateAdmin(_ adminID: Int, to details: NewAdmin) async throws -> AdminAccountInfo
    func setAdminPassword(_ adminID: Int, to password: String) async throws
    /// Switches an admin off (every sign-in ends) or back on; the answer is the admin as it now stands.
    func setAdmin(_ adminID: Int, enabled: Bool) async throws -> AdminAccountInfo
    func activity(page: Int, size: Int, accountID: Int?) async throws -> ActivityPage
    func signIns() async throws -> [SignInInfo]
    func endSignIn(_ id: String) async throws
    func access() async throws -> [PageAccess]
    func saveAccess(_ changes: [AccessChange]) async throws -> [PageAccess]
}

public struct AdminAccountsService: AdminAccountsServicing {
    private let client: APIClient
    private let base = "/api/v1/admin"

    public init(client: APIClient) {
        self.client = client
    }

    private struct Locked: Decodable, Sendable { let wasLocked: Bool }
    private struct Temporary: Decodable, Sendable { let temporaryPassword: String }
    private struct NewPassword: Encodable, Sendable { let newPassword: String }
    private struct Empty: Encodable, Sendable {}
    private struct Changes: Encodable, Sendable { let changes: [AccessChange] }

    public func people(page: Int, size: Int, search: String) async throws -> AdminPeoplePage {
        var query = ["page": String(page), "size": String(size)]
        let text = search.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { query["q"] = text }
        return try await client.get(AdminPeoplePage.self, path: "\(base)/accounts", query: query)
    }

    public func unlock(_ accountID: Int) async throws -> Bool {
        try await client.post(Locked.self, path: "\(base)/accounts/\(accountID)/unlock", body: Empty()).wasLocked
    }

    public func temporaryPassword(for accountID: Int) async throws -> String {
        try await client.post(Temporary.self, path: "\(base)/accounts/\(accountID)/temporary-password", body: Empty()).temporaryPassword
    }

    public func delete(_ accountID: Int) async throws {
        try await client.delete(path: "\(base)/accounts/\(accountID)")
    }

    public func admins() async throws -> [AdminAccountInfo] {
        try await client.getFresh([AdminAccountInfo].self, path: "\(base)/admins")
    }

    public func addAdmin(_ admin: NewAdmin) async throws -> AdminAccountInfo {
        try await client.post(AdminAccountInfo.self, path: "\(base)/admins", body: admin)
    }

    public func resendInvite(_ adminID: Int) async throws {
        try await client.post(path: "\(base)/admins/\(adminID)/invite", body: Empty())
    }

    public func updateAdmin(_ adminID: Int, to details: NewAdmin) async throws -> AdminAccountInfo {
        try await client.put(AdminAccountInfo.self, path: "\(base)/admins/\(adminID)", body: details)
    }

    public func setAdmin(_ adminID: Int, enabled: Bool) async throws -> AdminAccountInfo {
        try await client.post(AdminAccountInfo.self, path: "\(base)/admins/\(adminID)/\(enabled ? "enable" : "disable")", body: Empty())
    }

    public func setAdminPassword(_ adminID: Int, to password: String) async throws {
        try await client.put(path: "\(base)/admins/\(adminID)/password", body: NewPassword(newPassword: password))
    }

    public func activity(page: Int, size: Int, accountID: Int?) async throws -> ActivityPage {
        var query = ["page": String(page), "size": String(size)]
        if let accountID { query["accountId"] = String(accountID) }
        return try await client.get(ActivityPage.self, path: "\(base)/activity", query: query)
    }

    public func signIns() async throws -> [SignInInfo] {
        try await client.getFresh([SignInInfo].self, path: "\(base)/sessions")
    }

    public func endSignIn(_ id: String) async throws {
        try await client.delete(path: "\(base)/sessions/\(ProfileService.segment(id))")
    }

    public func access() async throws -> [PageAccess] {
        pagesOnly(try await client.getFresh([PageAccess].self, path: "\(base)/features"))
    }

    public func saveAccess(_ changes: [AccessChange]) async throws -> [PageAccess] {
        pagesOnly(try await client.put([PageAccess].self, path: "\(base)/features", body: Changes(changes: changes)))
    }

    /// The list also holds the switches of the website icons, which the web has on a page of their own.
    private func pagesOnly(_ rows: [PageAccess]) -> [PageAccess] { rows.filter { !$0.key.hasPrefix("link-") } }
}

/// Made-up answers for the demo data switch and the UI tests.
public final class DemoAdminAccountsService: AdminAccountsServicing, @unchecked Sendable {
    public init() {}

    public func people(page: Int, size: Int, search: String) async throws -> AdminPeoplePage {
        AdminPeoplePage(accounts: [
            AdminPerson(id: 7, firstName: "Demo", lastName: "Investor", email: "demo@example.com", countryCode: "US", createdAt: .now),
            AdminPerson(id: 8, firstName: "Locked", lastName: "Person", email: "locked@example.com", countryCode: "IN", locked: true, hasRecoveryCode: false),
        ])
    }

    public func unlock(_ accountID: Int) async throws -> Bool { true }
    public func temporaryPassword(for accountID: Int) async throws -> String { "Demo-1234-xyz" }
    public func delete(_ accountID: Int) async throws {}

    public func admins() async throws -> [AdminAccountInfo] {
        [AdminAccountInfo(id: 1, username: "admin", firstName: "Site", lastName: "Admin", email: "admin@example.com", createdAt: .now)]
    }

    public func addAdmin(_ admin: NewAdmin) async throws -> AdminAccountInfo {
        AdminAccountInfo(id: 2, username: admin.username, firstName: admin.firstName, lastName: admin.lastName, email: admin.email, createdAt: .now)
    }

    public func resendInvite(_ adminID: Int) async throws {}
    public func updateAdmin(_ adminID: Int, to details: NewAdmin) async throws -> AdminAccountInfo {
        AdminAccountInfo(id: adminID, username: details.username, firstName: details.firstName, lastName: details.lastName, email: details.email)
    }
    public func setAdminPassword(_ adminID: Int, to password: String) async throws {}
    public func setAdmin(_ adminID: Int, enabled: Bool) async throws -> AdminAccountInfo {
        AdminAccountInfo(id: adminID, username: "admin", firstName: "Site", lastName: "Admin", email: "admin@example.com",
                         status: enabled ? "ACTIVE" : "DISABLED")
    }

    public func activity(page: Int, size: Int, accountID: Int?) async throws -> ActivityPage {
        ActivityPage(activity: [ActivityLine(id: 1, accountId: 7, event: "LOGIN_SUCCESS", ipAddress: "10.0.0.2", occurredAt: .now)])
    }

    public func signIns() async throws -> [SignInInfo] {
        [SignInInfo(id: "a1", accountId: 7, createdAt: .now, lastActiveAt: .now, userAgent: "Safari")]
    }

    public func endSignIn(_ id: String) async throws {}

    public func access() async throws -> [PageAccess] {
        [PageAccess(key: "dashboard", label: "Dashboard", access: ["ADMIN": true, "USER": true]),
         PageAccess(key: "sectors", label: "Sectors", access: ["ADMIN": true, "USER": true], markets: [.us, .india],
                    marketAccess: ["US": ["ADMIN": true, "USER": true], "INDIA": ["ADMIN": true, "USER": false]])]
    }

    public func saveAccess(_ changes: [AccessChange]) async throws -> [PageAccess] { try await access() }
}

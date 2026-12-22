import Foundation

/// The signed-in person's profile, sign-ins and activity (folio-accounts-api; the access token is added by the transport).
public protocol ProfileServicing: Sendable {
    func profile() async throws -> Profile
    func save(_ update: ProfileUpdate) async throws -> Profile
    func options() async throws -> RegistrationOptions
    func signIns() async throws -> [SignInInfo]
    func endSignIn(_ id: String) async throws
    func activity(page: Int, size: Int) async throws -> ActivityPage
}

public struct ProfileService: ProfileServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func profile() async throws -> Profile {
        try await client.getFresh(Profile.self, path: "/api/v1/accounts/me")
    }

    public func save(_ update: ProfileUpdate) async throws -> Profile {
        try await client.put(Profile.self, path: "/api/v1/accounts/me", body: update)
    }

    public func options() async throws -> RegistrationOptions {
        try await client.get(RegistrationOptions.self, path: "/api/v1/registration/options")
    }

    public func signIns() async throws -> [SignInInfo] {
        try await client.getFresh([SignInInfo].self, path: "/api/v1/accounts/me/sessions")
    }

    public func endSignIn(_ id: String) async throws {
        try await client.delete(path: "/api/v1/accounts/me/sessions/\(Self.segment(id))")
    }

    public func activity(page: Int, size: Int) async throws -> ActivityPage {
        try await client.get(ActivityPage.self, path: "/api/v1/accounts/me/activity", query: ["page": String(page), "size": String(size)])
    }

    /// An id as one path segment (a session id is a UUID, but never trust it to be only that).
    static func segment(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? id
    }
}

/// Made-up answers for the demo data switch and the UI tests.
public struct DemoProfileService: ProfileServicing {
    public init() {}

    public func profile() async throws -> Profile {
        Profile(
            id: 7, firstName: "Demo", lastName: "Investor", email: "demo@example.com", dateOfBirth: "1990-04-02", age: 36,
            countryCode: "US", countryName: "United States", currencyCode: "USD", city: "Springfield", annualIncome: 90_000,
            riskTolerance: 6, riskCapacity: 5, retirementTargetAmount: 1_500_000, retirementTargetYear: 2055, currentYearTarget: 20_000)
    }

    public func save(_ update: ProfileUpdate) async throws -> Profile {
        var profile = try await profile()
        profile.firstName = update.firstName
        profile.lastName = update.lastName
        profile.city = update.city
        return profile
    }

    public func options() async throws -> RegistrationOptions {
        RegistrationOptions(
            countries: [CountryOption(code: "US", name: "United States", currencyCode: "USD"), CountryOption(code: "IN", name: "India", currencyCode: "INR")],
            professions: [NamedOption(id: 1, name: "Engineer"), NamedOption(id: 2, name: "Teacher")],
            sectors: [SectorOption(id: 1, name: "Technology", industries: [NamedOption(id: 10, name: "Software"), NamedOption(id: 11, name: "Semiconductors")])])
    }

    public func signIns() async throws -> [SignInInfo] {
        [SignInInfo(id: "s1", createdAt: .now, lastActiveAt: .now, userAgent: "Folio Pro iOS", current: true),
         SignInInfo(id: "s2", createdAt: .now.addingTimeInterval(-86_400), lastActiveAt: .now.addingTimeInterval(-3_600), userAgent: "Safari")]
    }

    public func endSignIn(_ id: String) async throws {}

    public func activity(page: Int, size: Int) async throws -> ActivityPage {
        ActivityPage(activity: [ActivityLine(id: 1, event: "LOGIN_SUCCESS", occurredAt: .now), ActivityLine(id: 2, event: "PASSWORD_CHANGED", occurredAt: .now.addingTimeInterval(-7_200))])
    }
}

/// The Settings record of the account (`GET` and `PUT /api/v1/accounts/me/preferences`).
public protocol PreferencesServicing: Sendable {
    func preferences() async throws -> Preferences
    func save(_ preferences: Preferences) async throws -> Preferences
}

public struct PreferencesService: PreferencesServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func preferences() async throws -> Preferences {
        try await client.getFresh(Preferences.self, path: "/api/v1/accounts/me/preferences")
    }

    public func save(_ preferences: Preferences) async throws -> Preferences {
        try await client.put(Preferences.self, path: "/api/v1/accounts/me/preferences", body: preferences)
    }
}

public final class DemoPreferencesService: PreferencesServicing, @unchecked Sendable {
    private let lock = NSLock()
    private var stored = Preferences.standard

    public init() {}

    public func preferences() async throws -> Preferences { lock.withLock { stored } }

    public func save(_ preferences: Preferences) async throws -> Preferences {
        lock.withLock { stored = preferences }
        return preferences
    }
}

/// The company details and store links: read by everyone (`GET /api/v1/site`, no sign in) and saved by the admin.
public protocol SiteServicing: Sendable {
    func site() async throws -> SiteSettings
    func save(_ settings: SiteSettings) async throws -> SiteSettings
}

public struct SiteService: SiteServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func site() async throws -> SiteSettings {
        try await client.get(SiteSettings.self, path: "/api/v1/site")
    }

    public func save(_ settings: SiteSettings) async throws -> SiteSettings {
        try await client.put(SiteSettings.self, path: "/api/v1/admin/site", body: settings)
    }
}

public final class DemoSiteService: SiteServicing, @unchecked Sendable {
    private let lock = NSLock()
    private var stored = SiteSettings(
        legalName: "Folio Pro Demo Ltd", registration: "", phone: "", email: "hello@example.com", address: "",
        website: "https://example.com", androidUrl: "", iosUrl: "", registrationOpen: true)

    public init() {}

    public func site() async throws -> SiteSettings { lock.withLock { stored } }

    public func save(_ settings: SiteSettings) async throws -> SiteSettings {
        lock.withLock { stored = settings }
        return settings
    }
}

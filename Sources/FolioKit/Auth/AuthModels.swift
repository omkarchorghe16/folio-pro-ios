import Foundation

public enum AccountRole: String, Codable, Sendable {
    case user = "USER"
    case admin = "ADMIN"
}

/// The answer of `POST /api/v1/auth/login`, `/auth/admin/login` and `/auth/refresh`.
struct TokenAnswer: Decodable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let expiresInSeconds: Int
    let role: AccountRole
    let accountId: Int?
    /// True after an admin gave the person a temporary password: they must choose their own first.
    let mustChangePassword: Bool?
}

/// A sign in as the phone keeps it (in the Keychain). The admin has no account id; like anyone it gets a refresh token.
public struct AuthSession: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date
    public var role: AccountRole
    public var accountId: Int?
    public var mustChangePassword: Bool

    public init(
        accessToken: String, refreshToken: String?, expiresAt: Date, role: AccountRole, accountId: Int?,
        mustChangePassword: Bool = false
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.role = role
        self.accountId = accountId
        self.mustChangePassword = mustChangePassword
    }

    init(_ answer: TokenAnswer, now: Date) {
        self.init(
            accessToken: answer.accessToken, refreshToken: answer.refreshToken,
            expiresAt: now.addingTimeInterval(TimeInterval(answer.expiresInSeconds)), role: answer.role,
            accountId: answer.accountId, mustChangePassword: answer.mustChangePassword ?? false)
    }

    public var isAdmin: Bool { role == .admin }
    /// The id the portfolio and watchlist paths use: the account's own, or 1 (the admin's data) for the admin.
    public var userID: Int { accountId ?? 1 }
}

/// The signed-in person's account, as far as the phone shows it.
public struct AccountInfo: Decodable, Equatable, Sendable {
    public let id: Int
    public let firstName: String
    public let lastName: String
    public let email: String
    public let hasRecoveryCode: Bool?
    public let mustChangePassword: Bool?

    public init(
        id: Int, firstName: String, lastName: String, email: String, hasRecoveryCode: Bool? = nil,
        mustChangePassword: Bool? = nil
    ) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.hasRecoveryCode = hasRecoveryCode
        self.mustChangePassword = mustChangePassword
    }

    public var fullName: String { "\(firstName) \(lastName)" }
}

public struct StateOption: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public var id: String { code }
}

public struct CountryOption: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public let currencyCode: String?
    /// Empty for a country without a state list; then the state is left blank.
    public let states: [StateOption]
    public var id: String { code }

    public init(code: String, name: String, currencyCode: String? = nil, states: [StateOption] = []) {
        self.code = code
        self.name = name
        self.currencyCode = currencyCode
        self.states = states
    }
}

public struct NamedOption: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let name: String

    public init(id: Int, name: String) {
        self.id = id
        self.name = name
    }
}

/// A sector with its industries, for the investment focus of the profile.
public struct SectorOption: Decodable, Equatable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let name: String
    public let industries: [NamedOption]

    public init(id: Int, name: String, industries: [NamedOption] = []) {
        self.id = id
        self.name = name
        self.industries = industries
    }
}

/// The lists of the registration form and the profile: countries with their states, professions, and sectors with industries.
public struct RegistrationOptions: Decodable, Equatable, Sendable {
    public let countries: [CountryOption]
    public let professions: [NamedOption]
    public let sectors: [SectorOption]

    public init(countries: [CountryOption], professions: [NamedOption] = [], sectors: [SectorOption] = []) {
        self.countries = countries
        self.professions = professions
        self.sectors = sectors
    }

    private enum Keys: String, CodingKey { case countries, professions, sectors }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        countries = try container.decode([CountryOption].self, forKey: .countries)
        professions = try container.decodeIfPresent([NamedOption].self, forKey: .professions) ?? []
        sectors = try container.decodeIfPresent([SectorOption].self, forKey: .sectors) ?? []
    }
}

/// What a new person tells the service. Date of birth and the investment focus are optional on the service and left out
/// here; they can be added on the web. `website` is the hidden robot field and stays empty.
public struct RegistrationRequest: Encodable, Equatable, Sendable {
    public var firstName: String
    public var lastName: String
    public var email: String
    public var password: String
    public var countryCode: String
    public var stateCode: String?
    public var website: String = ""
}

/// The saved account after a registration, with the recovery code that is shown only now.
public struct RegisteredAccount: Decodable, Equatable, Sendable {
    public let id: Int
    public let email: String
    public let recoveryCode: String
}

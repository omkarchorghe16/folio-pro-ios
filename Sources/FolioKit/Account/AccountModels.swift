import Foundation

/// An industry the person follows, as the profile lists it.
public struct InvestmentFocus: Decodable, Equatable, Hashable, Sendable {
    public let industryId: Int
    public let industryName: String
    public let sectorName: String
}

/// The saved account as the Profile screen shows and edits it (everything except the password and the recovery code).
public struct Profile: Decodable, Equatable, Sendable {
    public let id: Int
    public var firstName: String
    public var lastName: String
    public let email: String
    public var dateOfBirth: String?
    public let age: Int?
    public var countryCode: String
    public let countryName: String?
    public let currencyCode: String?
    public var stateCode: String?
    public let stateName: String?
    public var city: String?
    public var address: String?
    public var profession: NamedOption?
    public var annualIncome: Double?
    public var riskTolerance: Int?
    public var riskCapacity: Int?
    public var retirementTargetAmount: Double?
    public var retirementTargetYear: Int?
    public var currentYearTarget: Double?
    public var investmentFocus: [InvestmentFocus]
    public let createdAt: Date?

    public init(
        id: Int, firstName: String, lastName: String, email: String, dateOfBirth: String? = nil, age: Int? = nil,
        countryCode: String = "US", countryName: String? = nil, currencyCode: String? = nil, stateCode: String? = nil,
        stateName: String? = nil, city: String? = nil, address: String? = nil, profession: NamedOption? = nil,
        annualIncome: Double? = nil, riskTolerance: Int? = nil, riskCapacity: Int? = nil,
        retirementTargetAmount: Double? = nil, retirementTargetYear: Int? = nil, currentYearTarget: Double? = nil,
        investmentFocus: [InvestmentFocus] = [], createdAt: Date? = nil
    ) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.dateOfBirth = dateOfBirth
        self.age = age
        self.countryCode = countryCode
        self.countryName = countryName
        self.currencyCode = currencyCode
        self.stateCode = stateCode
        self.stateName = stateName
        self.city = city
        self.address = address
        self.profession = profession
        self.annualIncome = annualIncome
        self.riskTolerance = riskTolerance
        self.riskCapacity = riskCapacity
        self.retirementTargetAmount = retirementTargetAmount
        self.retirementTargetYear = retirementTargetYear
        self.currentYearTarget = currentYearTarget
        self.investmentFocus = investmentFocus
        self.createdAt = createdAt
    }

    private enum Keys: String, CodingKey {
        case id, firstName, lastName, email, dateOfBirth, age, countryCode, countryName, currencyCode, stateCode, stateName
        case city, address, profession, annualIncome, riskTolerance, riskCapacity, retirementTargetAmount
        case retirementTargetYear, currentYearTarget, investmentFocus, createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(Int.self, forKey: .id)
        firstName = try c.decode(String.self, forKey: .firstName)
        lastName = try c.decode(String.self, forKey: .lastName)
        email = try c.decode(String.self, forKey: .email)
        dateOfBirth = try c.decodeIfPresent(String.self, forKey: .dateOfBirth)
        age = try c.decodeIfPresent(Int.self, forKey: .age)
        countryCode = try c.decodeIfPresent(String.self, forKey: .countryCode) ?? "US"
        countryName = try c.decodeIfPresent(String.self, forKey: .countryName)
        currencyCode = try c.decodeIfPresent(String.self, forKey: .currencyCode)
        stateCode = try c.decodeIfPresent(String.self, forKey: .stateCode)
        stateName = try c.decodeIfPresent(String.self, forKey: .stateName)
        city = try c.decodeIfPresent(String.self, forKey: .city)
        address = try c.decodeIfPresent(String.self, forKey: .address)
        profession = try c.decodeIfPresent(NamedOption.self, forKey: .profession)
        annualIncome = try c.decodeIfPresent(Double.self, forKey: .annualIncome)
        riskTolerance = try c.decodeIfPresent(Int.self, forKey: .riskTolerance)
        riskCapacity = try c.decodeIfPresent(Int.self, forKey: .riskCapacity)
        retirementTargetAmount = try c.decodeIfPresent(Double.self, forKey: .retirementTargetAmount)
        retirementTargetYear = try c.decodeIfPresent(Int.self, forKey: .retirementTargetYear)
        currentYearTarget = try c.decodeIfPresent(Double.self, forKey: .currentYearTarget)
        investmentFocus = try c.decodeIfPresent([InvestmentFocus].self, forKey: .investmentFocus) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
    }

    public var fullName: String { "\(firstName) \(lastName)" }
}

/// What a profile save sends: the whole form without the email and password. A value left out is cleared by the service.
public struct ProfileUpdate: Encodable, Equatable, Sendable {
    public var firstName: String
    public var lastName: String
    public var dateOfBirth: String?
    public var countryCode: String
    public var stateCode: String?
    public var city: String?
    public var address: String?
    public var professionId: Int?
    public var annualIncome: Double?
    public var riskTolerance: Int?
    public var riskCapacity: Int?
    public var retirementTargetAmount: Double?
    public var retirementTargetYear: Int?
    public var currentYearTarget: Double?
    public var industryIds: [Int]
    /// The hidden field for robots; always empty.
    public var website: String = ""

    public init(_ profile: Profile) {
        firstName = profile.firstName
        lastName = profile.lastName
        dateOfBirth = profile.dateOfBirth
        countryCode = profile.countryCode
        stateCode = profile.stateCode
        city = profile.city
        address = profile.address
        professionId = profile.profession?.id
        annualIncome = profile.annualIncome
        riskTolerance = profile.riskTolerance
        riskCapacity = profile.riskCapacity
        retirementTargetAmount = profile.retirementTargetAmount
        retirementTargetYear = profile.retirementTargetYear
        currentYearTarget = profile.currentYearTarget
        industryIds = profile.investmentFocus.map(\.industryId)
    }
}

/// What the person chose on Settings, as folio-accounts-api keeps it for the account; the web app reads the same record.
public struct Preferences: Codable, Equatable, Sendable {
    public var startPage: String?
    public var defaultMarket: String
    public var hideAmounts: Bool
    public var dateFormat: String
    public var numberFormat: String
    public var compactTables: Bool
    public var aiProvider: String
    public var theme: String

    public static let standard = Preferences(
        startPage: nil, defaultMarket: "US", hideAmounts: false, dateFormat: "DMY", numberFormat: "AUTO",
        compactTables: false, aiProvider: "GEMINI", theme: "DARK")

    public init(
        startPage: String?, defaultMarket: String, hideAmounts: Bool, dateFormat: String, numberFormat: String,
        compactTables: Bool, aiProvider: String, theme: String
    ) {
        self.startPage = startPage
        self.defaultMarket = defaultMarket
        self.hideAmounts = hideAmounts
        self.dateFormat = dateFormat
        self.numberFormat = numberFormat
        self.compactTables = compactTables
        self.aiProvider = aiProvider
        self.theme = theme
    }

    /// A missing or unknown field counts as its default, whatever the service answers.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let standard = Preferences.standard
        startPage = try c.decodeIfPresent(String.self, forKey: .startPage)
        defaultMarket = try c.decodeIfPresent(String.self, forKey: .defaultMarket) ?? standard.defaultMarket
        hideAmounts = try c.decodeIfPresent(Bool.self, forKey: .hideAmounts) ?? standard.hideAmounts
        dateFormat = try c.decodeIfPresent(String.self, forKey: .dateFormat) ?? standard.dateFormat
        numberFormat = try c.decodeIfPresent(String.self, forKey: .numberFormat) ?? standard.numberFormat
        compactTables = try c.decodeIfPresent(Bool.self, forKey: .compactTables) ?? standard.compactTables
        aiProvider = try c.decodeIfPresent(String.self, forKey: .aiProvider) ?? standard.aiProvider
        theme = try c.decodeIfPresent(String.self, forKey: .theme) ?? standard.theme
    }

    private enum Keys: String, CodingKey {
        case startPage, defaultMarket, hideAmounts, dateFormat, numberFormat, compactTables, aiProvider, theme
    }

    /// What a new analysis asks for. Claude counts only for someone who may use it (`ClaudeAccess`); the backend refuses anyone else.
    public var aiChoice: AIProviderChoice {
        switch aiProvider {
        case "GROQ": .groq
        case "CLAUDE": .claude
        default: .auto
        }
    }
}

/// One active sign in of an account.
public struct SignInInfo: Decodable, Equatable, Sendable, Identifiable {
    public let id: String
    public let accountId: Int?
    public let createdAt: Date?
    public let lastActiveAt: Date?
    public let expiresAt: Date?
    public let ipAddress: String?
    public let userAgent: String?
    public let current: Bool

    public init(
        id: String, accountId: Int? = nil, createdAt: Date? = nil, lastActiveAt: Date? = nil, expiresAt: Date? = nil,
        ipAddress: String? = nil, userAgent: String? = nil, current: Bool = false
    ) {
        self.id = id
        self.accountId = accountId
        self.createdAt = createdAt
        self.lastActiveAt = lastActiveAt
        self.expiresAt = expiresAt
        self.ipAddress = ipAddress
        self.userAgent = userAgent
        self.current = current
    }
}

/// One line of sign-in activity.
public struct ActivityLine: Decodable, Equatable, Sendable, Identifiable {
    public let id: Int
    public let accountId: Int?
    public let event: String
    public let detail: String?
    public let ipAddress: String?
    public let occurredAt: Date?

    public init(id: Int, accountId: Int? = nil, event: String, detail: String? = nil, ipAddress: String? = nil, occurredAt: Date? = nil) {
        self.id = id
        self.accountId = accountId
        self.event = event
        self.detail = detail
        self.ipAddress = ipAddress
        self.occurredAt = occurredAt
    }

    /// The event in words: `PASSWORD_CHANGED` reads "Password changed".
    public var title: String {
        let words = event.lowercased().replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

public struct ActivityPage: Decodable, Equatable, Sendable {
    public let activity: [ActivityLine]
    public let page: Int
    public let size: Int
    public let total: Int

    public init(activity: [ActivityLine], page: Int = 0, size: Int = 20, total: Int? = nil) {
        self.activity = activity
        self.page = page
        self.size = size
        self.total = total ?? activity.count
    }

    public var hasMore: Bool { (page + 1) * size < total }
}

/// The company details and store links as folio-accounts-api keeps them; an empty value means not set.
public struct SiteSettings: Codable, Equatable, Sendable {
    public var legalName: String
    public var registration: String
    public var phone: String
    public var email: String
    public var address: String
    public var website: String
    public var androidUrl: String
    public var iosUrl: String
    /// False while the admin has closed registration.
    public var registrationOpen: Bool

    public static let empty = SiteSettings(
        legalName: "", registration: "", phone: "", email: "", address: "", website: "", androidUrl: "", iosUrl: "",
        registrationOpen: true)

    public init(
        legalName: String, registration: String, phone: String, email: String, address: String, website: String,
        androidUrl: String, iosUrl: String, registrationOpen: Bool
    ) {
        self.legalName = legalName
        self.registration = registration
        self.phone = phone
        self.email = email
        self.address = address
        self.website = website
        self.androidUrl = androidUrl
        self.iosUrl = iosUrl
        self.registrationOpen = registrationOpen
    }

    /// A missing field counts as empty (and registration as open).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        legalName = try c.decodeIfPresent(String.self, forKey: .legalName) ?? ""
        registration = try c.decodeIfPresent(String.self, forKey: .registration) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        website = try c.decodeIfPresent(String.self, forKey: .website) ?? ""
        androidUrl = try c.decodeIfPresent(String.self, forKey: .androidUrl) ?? ""
        iosUrl = try c.decodeIfPresent(String.self, forKey: .iosUrl) ?? ""
        registrationOpen = try c.decodeIfPresent(Bool.self, forKey: .registrationOpen) ?? true
    }

    private enum Keys: String, CodingKey {
        case legalName, registration, phone, email, address, website, androidUrl, iosUrl, registrationOpen
    }

    /// The details a visitor can read: the empty ones are left out.
    public var contactLines: [(label: String, value: String)] {
        [("Company", legalName), ("Registration", registration), ("Phone", phone), ("Email", email), ("Address", address),
         ("Website", website)].filter { !$0.value.isEmpty }
    }
}

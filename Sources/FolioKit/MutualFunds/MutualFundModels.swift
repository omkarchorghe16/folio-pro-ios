import Foundation

// The catalog of folio-market-feed-svc: amounts in crores of rupees; returns and weights in percent. Values can be null.

public struct FundCategory: Decodable, Equatable, Identifiable, Hashable, Sendable {
    public let key: String
    public let name: String
    public let fundCount: Int
    public var id: String { key }

    public init(key: String, name: String, fundCount: Int) {
        self.key = key
        self.name = name
        self.fundCount = fundCount
    }
}

public struct FundGroup: Decodable, Equatable, Identifiable, Sendable {
    public let name: String
    public let categories: [FundCategory]
    public var id: String { name }

    public init(name: String, categories: [FundCategory]) {
        self.name = name
        self.categories = categories
    }
}

public struct FundGroups: Decodable, Equatable, Sendable {
    public let groups: [FundGroup]
    public let dataAsOf: String?

    public init(groups: [FundGroup] = [], dataAsOf: String? = nil) {
        self.groups = groups
        self.dataAsOf = dataAsOf
    }
}

public struct FundRow: Decodable, Equatable, Identifiable, Sendable {
    public let schemeCode: String
    public let name: String
    public let categoryName: String?
    public let aumCrore: Double?
    public let expenseRatio: Double?
    public let return1y: Double?
    public let return3y: Double?
    public let return5y: Double?
    public var id: String { schemeCode }

    public init(schemeCode: String, name: String, categoryName: String? = nil, aumCrore: Double? = nil,
                expenseRatio: Double? = nil, return1y: Double? = nil, return3y: Double? = nil, return5y: Double? = nil) {
        self.schemeCode = schemeCode
        self.name = name
        self.categoryName = categoryName
        self.aumCrore = aumCrore
        self.expenseRatio = expenseRatio
        self.return1y = return1y
        self.return3y = return3y
        self.return5y = return5y
    }
}

/// A fund house with its funds (`GET /api/mutual-funds/amcs`).
public struct FundHouse: Decodable, Equatable, Identifiable, Hashable, Sendable {
    public let code: String
    public let name: String
    public let aumCrore: Double?
    public let fundCount: Int
    public var id: String { code }

    public init(code: String, name: String, aumCrore: Double? = nil, fundCount: Int = 0) {
        self.code = code
        self.name = name
        self.aumCrore = aumCrore
        self.fundCount = fundCount
    }

    private enum Keys: String, CodingKey { case code, name, aumCrore, fundCount }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        code = try c.decode(String.self, forKey: .code)
        name = try c.decode(String.self, forKey: .name)
        aumCrore = try c.decodeIfPresent(Double.self, forKey: .aumCrore)
        fundCount = try c.decodeIfPresent(Int.self, forKey: .fundCount) ?? 0
    }
}

public struct FundPage: Decodable, Equatable, Sendable {
    public let funds: [FundRow]
    public let total: Int
}

public enum FundSort: String, CaseIterable, Identifiable, Sendable {
    case size = "AUM", return1y = "RETURN_1Y", return3y = "RETURN_3Y", return5y = "RETURN_5Y"
    case expense = "EXPENSE_RATIO", name = "NAME"

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .size: "Largest first"
        case .return1y: "Best 1 year"
        case .return3y: "Best 3 years"
        case .return5y: "Best 5 years"
        case .expense: "Lowest expense"
        case .name: "Name"
        }
    }
    /// As on the web: cheapest and A to Z go up, everything else down.
    var ascending: Bool { self == .expense || self == .name }
}

public struct FundPreferences: Decodable, Equatable, Sendable {
    public var favoriteFunds: [String]
    public var favoriteCategories: [String]
    public var categoryOrder: [String]
    /// Per category key, the scheme codes from the top down.
    public var fundOrders: [String: [String]]

    public init(favoriteFunds: [String] = [], favoriteCategories: [String] = [], categoryOrder: [String] = [],
                fundOrders: [String: [String]] = [:]) {
        self.favoriteFunds = favoriteFunds
        self.favoriteCategories = favoriteCategories
        self.categoryOrder = categoryOrder
        self.fundOrders = fundOrders
    }

    private enum Keys: String, CodingKey { case favoriteFunds, favoriteCategories, categoryOrder, fundOrders }

    /// An answer saved on the phone by an older version has no fund orders.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        favoriteFunds = try c.decode([String].self, forKey: .favoriteFunds)
        favoriteCategories = try c.decode([String].self, forKey: .favoriteCategories)
        categoryOrder = try c.decode([String].self, forKey: .categoryOrder)
        fundOrders = try c.decodeIfPresent([String: [String]].self, forKey: .fundOrders) ?? [:]
    }
}

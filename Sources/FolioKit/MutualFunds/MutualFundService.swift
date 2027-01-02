import Foundation

public protocol MutualFundServicing: Sendable {
    func groups() async throws -> FundGroups
    /// Pages start at 0.
    func funds(category: String?, query: String, codes: [String], sort: FundSort, page: Int) async throws -> FundPage
    func fund(code: String) async throws -> FundDetail
    /// The funds of one fund house, a page at a time.
    func funds(house: String, sort: FundSort, page: Int) async throws -> FundPage
    /// The largest funds by assets.
    func topFunds(limit: Int) async throws -> [FundRow]
    /// The fund houses, largest first.
    func houses(limit: Int) async throws -> [FundHouse]
    func preferences() async throws -> FundPreferences
    func setFundFavorite(code: String, isFavorite: Bool) async throws
    func setCategoryFavorite(key: String, isFavorite: Bool) async throws
    /// Saves the order of every category (keys, top first); it applies within each type.
    func saveCategoryOrder(keys: [String]) async throws
    /// The largest funds of a category (at most 500), for the person's own order.
    func allFunds(category: String) async throws -> [FundRow]
    /// Saves the order of the funds of one category (scheme codes, top first).
    func saveFundOrder(category: String, codes: [String]) async throws
}

/// The catalog from folio-market-feed-svc (its own tables) and the favorites from folio-portfolio-api.
public struct MutualFundService: MutualFundServicing {
    public static let pageSize = 30
    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    private var user: String { "/api/v1/users/\(userID)" }

    public func groups() async throws -> FundGroups {
        try await client.get(FundGroups.self, path: "/api/mutual-funds/groups", query: [:])
    }

    public func funds(category: String?, query: String, codes: [String], sort: FundSort, page: Int) async throws -> FundPage {
        var parameters = ["sort": sort.rawValue, "ascending": String(sort.ascending), "page": String(page),
                          "size": String(Self.pageSize)]
        parameters["category"] = category
        if !query.isEmpty { parameters["q"] = query }
        if !codes.isEmpty {
            parameters["codes"] = codes.joined(separator: ",")
            parameters["size"] = String(codes.count)
        }
        return try await client.get(FundPage.self, path: "/api/mutual-funds/funds", query: parameters)
    }

    public func fund(code: String) async throws -> FundDetail {
        try await client.get(FundDetail.self, path: "/api/mutual-funds/funds/\(code)", query: [:])
    }

    public func funds(house: String, sort: FundSort, page: Int) async throws -> FundPage {
        try await client.get(FundPage.self, path: "/api/mutual-funds/funds",
                             query: ["amc": house, "sort": sort.rawValue, "ascending": String(sort.ascending), "page": String(page),
                                     "size": String(Self.pageSize)])
    }

    public func topFunds(limit: Int) async throws -> [FundRow] {
        try await client.get([FundRow].self, path: "/api/mutual-funds/top-funds", query: ["limit": String(limit)])
    }

    public func houses(limit: Int) async throws -> [FundHouse] {
        try await client.get([FundHouse].self, path: "/api/mutual-funds/amcs", query: ["limit": String(limit)])
    }

    public func preferences() async throws -> FundPreferences {
        try await client.get(FundPreferences.self, path: "\(user)/mutual-fund-preferences", query: [:])
    }

    public func setFundFavorite(code: String, isFavorite: Bool) async throws {
        try await client.put(path: "\(user)/favorite-mutual-funds/\(code)", body: Favorite(isFavorite: isFavorite))
    }

    public func setCategoryFavorite(key: String, isFavorite: Bool) async throws {
        try await client.put(path: "\(user)/favorite-mutual-fund-categories/\(key)", body: Favorite(isFavorite: isFavorite))
    }

    public func saveCategoryOrder(keys: [String]) async throws {
        try await client.put(path: "\(user)/mutual-fund-order/categories", body: CategoryOrder(categoryKeys: keys))
    }

    public func allFunds(category: String) async throws -> [FundRow] {
        try await client.get(FundPage.self, path: "/api/mutual-funds/funds",
                             query: ["category": category, "sort": FundSort.size.rawValue, "ascending": "false", "page": "0", "size": "500"]).funds
    }

    public func saveFundOrder(category: String, codes: [String]) async throws {
        try await client.put(path: "\(user)/mutual-fund-order/categories/\(category)", body: FundOrder(schemeCodes: codes))
    }

    private struct FundOrder: Encodable, Sendable { let schemeCodes: [String] }
    private struct Favorite: Encodable, Sendable { let isFavorite: Bool }
    private struct CategoryOrder: Encodable, Sendable { let categoryKeys: [String] }
}

public struct DemoMutualFundService: MutualFundServicing {
    public init() {}

    private var rows: [FundRow] {
        [FundRow(schemeCode: "D1", name: "Demo Flexi Cap Fund", categoryName: "Flexi Cap", aumCrore: 1200,
                 expenseRatio: 0.7, return1y: 9.5, return3y: 12.1, return5y: 11),
         FundRow(schemeCode: "D2", name: "Demo Value Fund", categoryName: "Flexi Cap", aumCrore: 800,
                 expenseRatio: 0.9, return1y: 7.2)]
    }

    public func groups() async throws -> FundGroups {
        FundGroups(groups: [FundGroup(name: "Equity", categories: [FundCategory(key: "equity-flexi-cap", name: "Flexi Cap", fundCount: 2)])],
                   dataAsOf: "2026-12-01")
    }

    public func funds(category: String?, query: String, codes: [String], sort: FundSort, page: Int) async throws -> FundPage {
        let found = rows.filter {
            (codes.isEmpty || codes.contains($0.schemeCode)) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))
        }
        return FundPage(funds: found, total: found.count)
    }

    public func fund(code: String) async throws -> FundDetail {
        let isValue = code == "D2"
        let companies = isValue ? [("Gamma Ltd", 9.0), ("Delta Ltd", 4)] : [("Gamma Ltd", 8), ("Alpha Corp", 6)]
        let holdings = companies.map { #"{"companyName":"\#($0)","instrumentName":"Equity","weightPercent":\#($1)}"# }.joined(separator: ",")
        let json = """
        {"name":"\(isValue ? "Demo Value Fund" : "Demo Flexi Cap Fund")","nav":\(isValue ? 24.2 : 42.5),"navDate":"\(FundDay.text())",
         "slug":"demo-fund","isin":"INF000000000","aumCrore":\(isValue ? 800 : 1200),"expenseRatio":\(isValue ? 0.9 : 0.7),
         "category":{"key":"equity-flexi-cap","group":"Equity","name":"Flexi Cap"},
         "returns":{"return1y":\(isValue ? 7.2 : 9.5),"categoryReturn1y":9},"holdings":[\(holdings)],
         "sectorAllocation":[{"name":"Financial Services","percent":\(isValue ? 40 : 30)},{"name":"Technology","percent":\(isValue ? 15 : 35)}]}
        """
        return try JSONDecoder().decode(FundDetail.self, from: Data(json.utf8))
    }

    public func funds(house: String, sort: FundSort, page: Int) async throws -> FundPage {
        FundPage(funds: Array(rows.prefix(1)), total: 1)
    }

    public func topFunds(limit: Int) async throws -> [FundRow] { Array(rows.prefix(limit)) }

    public func houses(limit: Int) async throws -> [FundHouse] {
        [FundHouse(code: "DEMO", name: "Demo Mutual Fund", aumCrore: 2000, fundCount: 2)]
    }

    public func preferences() async throws -> FundPreferences { FundPreferences() }
    public func setFundFavorite(code: String, isFavorite: Bool) async throws {}
    public func setCategoryFavorite(key: String, isFavorite: Bool) async throws {}
    public func saveCategoryOrder(keys: [String]) async throws {}
    public func allFunds(category: String) async throws -> [FundRow] { rows }
    public func saveFundOrder(category: String, codes: [String]) async throws {}
}

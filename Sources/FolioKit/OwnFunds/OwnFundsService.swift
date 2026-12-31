import Foundation

public protocol OwnFundsServicing: Sendable {
    /// Newest first.
    func purchases() async throws -> [FundPurchase]
    func create(_ purchase: FundPurchaseRequest) async throws
    func update(purchase id: Int, _ change: FundPurchaseRequest) async throws
    func delete(purchase id: Int) async throws
    func sales() async throws -> [FundSale]
    func create(_ sale: FundSaleRequest) async throws
    func update(sale id: Int, _ change: FundSaleRequest) async throws
    func delete(sale id: Int) async throws
    /// What a SIP bought month by month, oldest first, from past NAVs.
    func instalments(_ query: InstalmentQuery) async throws -> [FundInstalment]
}

/// Purchases and sales from folio-portfolio-api, past NAVs from folio-market-feed-svc. Nothing is ordered anywhere.
public struct OwnFundsService: OwnFundsServicing {
    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    private var purchasesPath: String { "/api/v1/users/\(userID)/mutual-fund-purchases" }
    private var salesPath: String { "/api/v1/users/\(userID)/mutual-fund-sales" }

    public func purchases() async throws -> [FundPurchase] { try await client.get([FundPurchase].self, path: purchasesPath) }
    public func create(_ purchase: FundPurchaseRequest) async throws { try await client.post(path: purchasesPath, body: purchase) }
    public func update(purchase id: Int, _ change: FundPurchaseRequest) async throws {
        try await client.put(path: "\(purchasesPath)/\(id)", body: change)
    }
    public func delete(purchase id: Int) async throws { try await client.delete(path: "\(purchasesPath)/\(id)") }

    public func sales() async throws -> [FundSale] { try await client.get([FundSale].self, path: salesPath) }
    public func create(_ sale: FundSaleRequest) async throws { try await client.post(path: salesPath, body: sale) }
    public func update(sale id: Int, _ change: FundSaleRequest) async throws { try await client.put(path: "\(salesPath)/\(id)", body: change) }
    public func delete(sale id: Int) async throws { try await client.delete(path: "\(salesPath)/\(id)") }

    public func instalments(_ query: InstalmentQuery) async throws -> [FundInstalment] {
        struct Answer: Decodable, Sendable { let instalments: [FundInstalment] }
        var parameters = ["planType": query.plan.rawValue, "amount": "\(Decimal(rounding: query.amount, places: 2))", "startDate": query.startDate]
        parameters["endDate"] = query.endDate
        return try await client.get(Answer.self, path: "/api/mutual-funds/funds/\(query.schemeCode)/instalments", query: parameters).instalments
    }
}

/// Made-up purchases and sales in the two demo funds. Changes last until the app is closed.
public final class DemoOwnFundsService: OwnFundsServicing, @unchecked Sendable {
    private let lock = NSLock()
    private var bought = [
        FundPurchase(id: 3, schemeCode: "D1", fundName: "Demo Flexi Cap Fund", planType: .direct, investmentType: .sip,
                     purchaseDate: "2026-02-05", sipAmount: 5_000),
        FundPurchase(id: 2, schemeCode: "D1", fundName: "Demo Flexi Cap Fund", planType: .direct, investmentType: .lumpSum,
                     purchaseDate: "2024-06-10", amount: 100_000, units: 3_200),
        FundPurchase(id: 1, schemeCode: "D2", fundName: "Demo Value Fund", planType: .direct, investmentType: .lumpSum,
                     purchaseDate: "2024-03-12", amount: 60_000, units: 4_000),
    ]
    private var sold = [
        FundSale(id: 1, schemeCode: "D2", fundName: "Demo Value Fund", planType: .direct, saleDate: "2026-03-20", units: 1_500, amount: 30_000),
    ]
    private var lastID = 100

    public init() {}

    public func purchases() async throws -> [FundPurchase] { lock.withLock { bought } }

    public func create(_ purchase: FundPurchaseRequest) async throws {
        lock.withLock {
            lastID += 1
            bought.insert(Self.purchase(lastID, purchase.schemeCode ?? "D1", purchase.fundName ?? "", purchase), at: 0)
        }
    }

    public func update(purchase id: Int, _ change: FundPurchaseRequest) async throws {
        lock.withLock {
            guard let place = bought.firstIndex(where: { $0.id == id }) else { return }
            bought[place] = Self.purchase(id, bought[place].schemeCode, bought[place].fundName, change)
        }
    }

    public func delete(purchase id: Int) async throws { lock.withLock { bought.removeAll { $0.id == id } } }
    public func sales() async throws -> [FundSale] { lock.withLock { sold } }

    public func create(_ sale: FundSaleRequest) async throws {
        lock.withLock {
            lastID += 1
            sold.append(FundSale(id: lastID, schemeCode: sale.schemeCode ?? "D1", fundName: sale.fundName ?? "", planType: sale.planType ?? .direct,
                                 saleDate: sale.saleDate, units: sale.units.double, amount: sale.amount.double))
        }
    }

    public func update(sale id: Int, _ change: FundSaleRequest) async throws {
        lock.withLock {
            guard let place = sold.firstIndex(where: { $0.id == id }) else { return }
            let old = sold[place]
            sold[place] = FundSale(id: id, schemeCode: old.schemeCode, fundName: old.fundName, planType: old.planType,
                                   saleDate: change.saleDate, units: change.units.double, amount: change.amount.double)
        }
    }

    public func delete(sale id: Int) async throws { lock.withLock { sold.removeAll { $0.id == id } } }

    /// A NAV that rose by a hundredth of today's a month.
    public func instalments(_ query: InstalmentQuery) async throws -> [FundInstalment] {
        let today = FundDay.text()
        let latest = query.schemeCode == "D2" ? 24.2 : 42.5
        return FundDay.monthly(from: query.startDate, until: min(query.endDate ?? today, today)).map { day in
            let nav = latest * max(0.4, 1 - (FundDay.days(from: day, to: today) ?? 0) / 3_000)
            return FundInstalment(date: day, navDate: day, nav: nav, amount: query.amount, units: query.amount / nav)
        }
    }

    private static func purchase(_ id: Int, _ code: String, _ name: String, _ request: FundPurchaseRequest) -> FundPurchase {
        let draft = request.draft(schemeCode: code)
        return FundPurchase(id: id, schemeCode: code, fundName: name, planType: draft.planType, investmentType: draft.investmentType,
                            purchaseDate: draft.purchaseDate, amount: draft.amount, units: draft.units, sipAmount: draft.sipAmount,
                            sipEndDate: draft.sipEndDate, totalsDate: draft.totalsDate)
    }
}

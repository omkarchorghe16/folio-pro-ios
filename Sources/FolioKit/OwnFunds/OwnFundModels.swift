import Foundation

// What a person bought and sold in mutual funds (folio-portfolio-api) and what a SIP bought month by month (folio-market-feed-svc).
// Days are yyyy-MM-dd texts, as the backends send them, and amounts are rupees.

/// A Regular plan pays a distributor, so its NAV is lower than the Direct plan's.
public enum FundPlan: String, Codable, CaseIterable, Identifiable, Sendable {
    case direct = "DIRECT", regular = "REGULAR"
    public var id: String { rawValue }
    public var title: String { self == .direct ? "Direct" : "Regular" }
}

/// A SIP invests the same amount every month.
public enum FundInvestmentType: String, Codable, Sendable {
    case sip = "SIP", lumpSum = "LUMP_SUM"
}

/// One lump sum or SIP in a fund. The backend leaves out what is not known.
public struct FundPurchase: Decodable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let schemeCode: String
    public let fundName: String
    public let planType: FundPlan
    public var investmentType: FundInvestmentType?
    /// Day of the lump sum, or of the first SIP instalment.
    public var purchaseDate: String?
    /// For a SIP the total up to `totalsDate`; nil when it is worked out from the instalments.
    public var amount: Double?
    public var units: Double?
    /// Per month.
    public var sipAmount: Double?
    /// Nil while the SIP runs.
    public var sipEndDate: String?
    /// Up to when a SIP's amount and units count. Later instalments come on top.
    public var totalsDate: String?
}

/// What is sent to save an entry. A change has no fund: that cannot be changed.
public struct FundPurchaseRequest: Encodable, Equatable, Sendable {
    public var schemeCode: String?
    public var fundName: String?
    public var planType: FundPlan
    public var investmentType: FundInvestmentType?
    public var purchaseDate: String?
    public var amount: Decimal?
    public var units: Decimal?
    public var sipAmount: Decimal?
    public var sipEndDate: String?
    public var totalsDate: String?

    /// The entry as it would be saved, to work out what it comes to.
    func draft(schemeCode: String) -> FundPurchase {
        FundPurchase(id: 0, schemeCode: schemeCode, fundName: "", planType: planType, investmentType: investmentType,
                     purchaseDate: purchaseDate, amount: amount?.double, units: units?.double, sipAmount: sipAmount?.double,
                     sipEndDate: sipEndDate, totalsDate: totalsDate)
    }
}

/// Units that were sold. The purchases they came from stay as they were.
public struct FundSale: Decodable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let schemeCode: String
    public let fundName: String
    public let planType: FundPlan
    public let saleDate: String
    public let units: Double
    /// What was received.
    public let amount: Double
}

/// What is sent to save a sale. A change has no fund and plan.
public struct FundSaleRequest: Encodable, Equatable, Sendable {
    public var schemeCode: String?
    public var fundName: String?
    public var planType: FundPlan?
    public var saleDate: String
    public var units: Decimal
    public var amount: Decimal
}

/// One monthly purchase of a SIP, bought at the NAV of its day or of the next working day.
public struct FundInstalment: Decodable, Equatable, Sendable {
    public let date: String
    public let navDate: String
    public let nav: Double
    public let amount: Double
    public let units: Double
}

public struct InstalmentQuery: Equatable, Sendable {
    public let schemeCode: String
    public let plan: FundPlan
    public let amount: Double
    public let startDate: String
    /// Today when nil. Equal dates give a single purchase.
    public let endDate: String?
}

/// One plan of one fund. The two plans have different NAVs, so they are held and sold apart.
public struct FundPlanRef: Equatable, Sendable {
    public let schemeCode: String
    public let plan: FundPlan
    public let name: String
    /// The latest one, when known.
    public var nav: Double?
    public var navDate: String?

    public var key: String { Self.key(schemeCode, plan) }
    static func key(_ schemeCode: String, _ plan: FundPlan) -> String { "\(schemeCode)-\(plan.rawValue)" }

    public init(schemeCode: String, plan: FundPlan, name: String, nav: Double? = nil, navDate: String? = nil) {
        self.schemeCode = schemeCode
        self.plan = plan
        self.name = name
        self.nav = nav
        self.navDate = navDate
    }
}

extension FundPurchase { var planKey: String { FundPlanRef.key(schemeCode, planType) } }
extension FundSale { var planKey: String { FundPlanRef.key(schemeCode, planType) } }

extension Decimal {
    var double: Double { NSDecimalNumber(decimal: self).doubleValue }

    /// Rounded for the backend, which refuses more decimals.
    init(rounding value: Double, places: Int) {
        self = Decimal(string: String(format: "%.\(places)f", value), locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}

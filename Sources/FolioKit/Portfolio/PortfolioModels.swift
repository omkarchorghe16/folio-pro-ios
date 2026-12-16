import Foundation

public struct PortfolioTotals: Codable, Equatable, Sendable {
    public let investedAmount: Double
    public let currentValue: Double
    public let profit: Double
    public let profitPercent: Double?
    public let monthlyReturnPercent: Double?

    public init(investedAmount: Double, currentValue: Double, profit: Double, profitPercent: Double? = nil, monthlyReturnPercent: Double? = nil) {
        self.investedAmount = investedAmount
        self.currentValue = currentValue
        self.profit = profit
        self.profitPercent = profitPercent
        self.monthlyReturnPercent = monthlyReturnPercent
    }
}

public struct PortfolioSubAsset: Codable, Equatable, Identifiable, Sendable {
    public let subAssetType: String
    public let name: String
    public let investedAmount: Double
    public let currentValue: Double
    public let profit: Double
    public let profitPercent: Double?

    public var id: String { subAssetType }

    public init(subAssetType: String, name: String, investedAmount: Double, currentValue: Double, profit: Double, profitPercent: Double? = nil) {
        self.subAssetType = subAssetType
        self.name = name
        self.investedAmount = investedAmount
        self.currentValue = currentValue
        self.profit = profit
        self.profitPercent = profitPercent
    }
}

/// One asset type (Stocks, Gold, …) with its amounts, which are the sum of `subAssets` when there are any.
public struct PortfolioAsset: Codable, Equatable, Identifiable, Sendable {
    public let assetType: String
    public let name: String
    public let investedAmount: Double
    public let currentValue: Double
    public let profit: Double
    public let profitPercent: Double?
    public let allocationPercent: Double?
    public let subAssets: [PortfolioSubAsset]

    public var id: String { assetType }

    public init(assetType: String, name: String, investedAmount: Double, currentValue: Double, profit: Double,
                profitPercent: Double? = nil, allocationPercent: Double? = nil, subAssets: [PortfolioSubAsset] = []) {
        self.assetType = assetType
        self.name = name
        self.investedAmount = investedAmount
        self.currentValue = currentValue
        self.profit = profit
        self.profitPercent = profitPercent
        self.allocationPercent = allocationPercent
        self.subAssets = subAssets
    }
}

public struct PortfolioHistoryPoint: Codable, Equatable, Identifiable, Sendable {
    /// `yyyy-MM`.
    public let month: String
    public let investedAmount: Double
    public let currentValue: Double
    public let profit: Double

    public var id: String { month }

    public init(month: String, investedAmount: Double, currentValue: Double, profit: Double) {
        self.month = month
        self.investedAmount = investedAmount
        self.currentValue = currentValue
        self.profit = profit
    }
}

/// `GET /api/v1/users/{id}/portfolio-entries/{US|India}/summary`. The backend leaves out `latestMonth` and `totals`
/// when nothing is recorded.
public struct PortfolioSummary: Codable, Equatable, Sendable {
    public let currency: String
    public let latestMonth: String?
    public let totals: PortfolioTotals?
    public let assets: [PortfolioAsset]
    /// Oldest first.
    public let history: [PortfolioHistoryPoint]

    public init(currency: String, latestMonth: String? = nil, totals: PortfolioTotals? = nil,
                assets: [PortfolioAsset] = [], history: [PortfolioHistoryPoint] = []) {
        self.currency = currency
        self.latestMonth = latestMonth
        self.totals = totals
        self.assets = assets
        self.history = history
    }

    public var isEmpty: Bool { totals == nil && assets.isEmpty }
}

/// What the user owns of one stock or ETF; `averageCost` is per share and `quantity` may be unknown.
public struct StockHolding: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let currency: String
    public let symbol: String
    public let name: String
    public let assetType: String
    public let quantity: Double?
    public let averageCost: Double
    public let sector: String?

    public init(id: Int, currency: String, symbol: String, name: String, assetType: String = "STOCK",
                quantity: Double? = nil, averageCost: Double, sector: String? = nil) {
        self.id = id
        self.currency = currency
        self.symbol = symbol
        self.name = name
        self.assetType = assetType
        self.quantity = quantity
        self.averageCost = averageCost
        self.sector = sector
    }
}

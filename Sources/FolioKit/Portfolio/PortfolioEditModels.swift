import Foundation

/// An asset type of the user; `assetType` is a fixed code. Hidden ones keep the amounts of past months.
public struct PortfolioAssetType: Codable, Equatable, Sendable {
    public let assetType: String
    public let name: String
    public let hidden: Bool

    public init(assetType: String, name: String, hidden: Bool = false) {
        self.assetType = assetType
        self.name = name
        self.hidden = hidden
    }
}

public struct PortfolioSubAssetType: Codable, Equatable, Sendable {
    public let subAssetType: String
    public let assetType: String
    public let name: String
    public let hidden: Bool

    public init(subAssetType: String, assetType: String, name: String, hidden: Bool = false) {
        self.subAssetType = subAssetType
        self.assetType = assetType
        self.name = name
        self.hidden = hidden
    }
}

/// Amounts of one asset type, or of one of its sub asset types, in one month.
public struct PortfolioEntry: Codable, Equatable, Sendable {
    public let assetType: String
    public let subAssetType: String?
    public let investedAmount: Decimal
    public let currentValue: Decimal

    public init(assetType: String, subAssetType: String? = nil, investedAmount: Decimal, currentValue: Decimal) {
        self.assetType = assetType
        self.subAssetType = subAssetType
        self.investedAmount = investedAmount
        self.currentValue = currentValue
    }
}

/// `GET .../months/{yyyy-MM}`. When `saved` is false the entries are copied from `sourceMonth`, if there is one.
public struct PortfolioMonth: Codable, Equatable, Sendable {
    public let month: String
    public let saved: Bool
    public let sourceMonth: String?
    public let entries: [PortfolioEntry]
    public let assetTypes: [PortfolioAssetType]
    public let subAssetTypes: [PortfolioSubAssetType]

    public init(month: String, saved: Bool, sourceMonth: String? = nil, entries: [PortfolioEntry] = [],
                assetTypes: [PortfolioAssetType] = [], subAssetTypes: [PortfolioSubAssetType] = []) {
        self.month = month
        self.saved = saved
        self.sourceMonth = sourceMonth
        self.entries = entries
        self.assetTypes = assetTypes
        self.subAssetTypes = subAssetTypes
    }
}

/// Replaces the month: an asset type left out of `entries` loses its amounts. The type lists hold new and changed ones.
public struct PortfolioMonthRequest: Codable, Equatable, Sendable {
    public let entries: [PortfolioEntry]
    public let assetTypes: [PortfolioAssetType]
    public let subAssetTypes: [PortfolioSubAssetType]
}

/// Replaces quantity, average cost and sector; without a quantity or sector the holding has none.
public struct HoldingPosition: Codable, Equatable, Sendable {
    public let quantity: Decimal?
    public let averageCost: Decimal
    public let sector: String?

    public init(quantity: Decimal?, averageCost: Decimal, sector: String?) {
        self.quantity = quantity
        self.averageCost = averageCost
        self.sector = sector
    }
}

public struct NewHolding: Codable, Equatable, Sendable {
    public let symbol: String
    public let name: String
    public let assetType: String
    public let quantity: Decimal?
    public let averageCost: Decimal
    public let sector: String?
}

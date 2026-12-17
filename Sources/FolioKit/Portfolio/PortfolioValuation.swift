import Foundation

/// The two asset types that can be valued from the stock holdings.
public enum HeldAssetType: String, CaseIterable, Sendable {
    case stocks = "STOCKS"
    case etfs = "ETFS"

    public var name: String { self == .stocks ? "Stocks" : "ETFs" }
    var holdingType: String { self == .stocks ? "STOCK" : "ETF" }
}

/// Where one of those asset types gets its amounts.
public struct ValueSource: Equatable, Sendable {
    public let usesHoldings: Bool
    /// False while no holding has both a quantity and a price.
    public let hasHoldingsValue: Bool
    public let hasTypedAmount: Bool
    /// Holdings left out of the holdings amount, for want of a quantity or a price.
    public let leftOut: Int
}

/// Puts the value of the stock and ETF holdings in place of the typed Stocks and ETFs amounts, unless the user chose
/// the typed amount (the same rules as the web app's `portfolio-valuation.ts`).
public struct PortfolioValuation: Equatable, Sendable {
    public let summary: PortfolioSummary
    /// Only for asset types with holdings.
    public let sources: [HeldAssetType: ValueSource]

    public init(summary: PortfolioSummary, rows: [HoldingRow], manualTypes: Set<String>) {
        var assets = summary.assets
        var added: [PortfolioAsset] = []
        var sources: [HeldAssetType: ValueSource] = [:]
        var replaced = false
        for type in HeldAssetType.allCases {
            let held = rows.filter { $0.holding.assetType == type.holdingType }
            guard !held.isEmpty else { continue }
            let totals = HoldingTotals(rows: held)
            let index = assets.firstIndex { $0.assetType == type.rawValue }
            // The typed amount also stands in while the holdings have no value.
            let usesHoldings = totals != nil && !(manualTypes.contains(type.rawValue) && index != nil)
            sources[type] = ValueSource(usesHoldings: usesHoldings, hasHoldingsValue: totals != nil,
                                        hasTypedAmount: index != nil, leftOut: held.count - (totals?.valuedCount ?? 0))
            guard usesHoldings, let totals else { continue }
            replaced = true
            // Typed sub asset types do not add up to the holdings' value, so they are not listed.
            let asset = Self.asset(type.rawValue, index.map { assets[$0].name } ?? type.name,
                                   invested: Self.cents(totals.invested), value: Self.cents(totals.currentValue))
            if let index { assets[index] = asset } else { added.append(asset) }
        }
        self.sources = sources
        self.summary = replaced ? Self.recalculated(summary, added + assets) : summary
    }

    /// What the user should know about holdings that are not counted.
    public var notes: [String] {
        HeldAssetType.allCases.compactMap { type in
            guard let source = sources[type] else { return nil }
            if !source.hasHoldingsValue { return "\(type.name): your holdings have no price or quantity yet, so they are not used." }
            return source.leftOut > 0 ? "\(type.name): \(source.leftOut) without a price or quantity, left out of the holdings value." : nil
        }
    }

    private static func asset(_ type: String, _ name: String, invested: Double, value: Double,
                              allocation: Double? = nil, subAssets: [PortfolioSubAsset] = []) -> PortfolioAsset {
        let profit = cents(value - invested)
        return PortfolioAsset(assetType: type, name: name, investedAmount: invested, currentValue: value, profit: profit,
                              profitPercent: percent(profit, of: invested), allocationPercent: allocation, subAssets: subAssets)
    }

    private static func recalculated(_ summary: PortfolioSummary, _ assets: [PortfolioAsset]) -> PortfolioSummary {
        let invested = cents(assets.reduce(0) { $0 + $1.investedAmount })
        let value = cents(assets.reduce(0) { $0 + $1.currentValue })
        let profit = cents(value - invested)
        // No monthly return: earlier months hold typed amounts only.
        let totals = PortfolioTotals(investedAmount: invested, currentValue: value, profit: profit,
                                     profitPercent: percent(profit, of: invested))
        let shared = assets.map { item in
            PortfolioAsset(assetType: item.assetType, name: item.name, investedAmount: item.investedAmount,
                           currentValue: item.currentValue, profit: item.profit, profitPercent: item.profitPercent,
                           allocationPercent: percent(item.currentValue, of: value), subAssets: item.subAssets)
        }
        return PortfolioSummary(currency: summary.currency, latestMonth: summary.latestMonth, totals: totals,
                                assets: shared, history: summary.history)
    }

    private static func cents(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    private static func percent(_ part: Double, of whole: Double) -> Double? {
        whole == 0 ? nil : cents(part / whole * 100)
    }
}

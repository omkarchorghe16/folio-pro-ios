import Foundation

/// A holding joined with its price. A value that needs a price or a quantity is nil while there is none.
public struct HoldingRow: Equatable, Identifiable, Sendable {
    public let holding: StockHolding
    public let invested: Double?
    public let price: Double?
    public let dayChangePercent: Double?
    public let currentValue: Double?
    public let profit: Double?
    public let profitPercent: Double?

    public var id: Int { holding.id }

    /// The same rules as the web app (`holding-calculations.ts`).
    public init(holding: StockHolding, quote: Quote?) {
        self.holding = holding
        let quantity = holding.quantity
        let price = quote?.price
        self.price = price
        dayChangePercent = quote?.changePercent
        invested = quantity.map { $0 * holding.averageCost }
        if let quantity, let price { currentValue = quantity * price } else { currentValue = nil }
        if let currentValue, let invested { profit = currentValue - invested } else { profit = nil }
        // The same for any quantity, so it is shown without one too.
        profitPercent = price.flatMap { Self.percent(of: $0 - holding.averageCost, in: holding.averageCost) }
    }

    static func percent(of part: Double, in whole: Double) -> Double? {
        whole == 0 ? nil : part / whole * 100
    }
}

/// Totals over the holdings that have both a price and a quantity, so value, invested and profit describe the same shares.
public struct HoldingTotals: Equatable, Sendable {
    public let invested: Double
    public let currentValue: Double
    public let profit: Double
    public let profitPercent: Double?
    public let valuedCount: Int
    public let count: Int

    /// Nil when no holding has both a price and a quantity.
    public init?(rows: [HoldingRow]) {
        let valued = rows.filter { $0.currentValue != nil }
        guard !valued.isEmpty else { return nil }
        invested = valued.reduce(0) { $0 + ($1.invested ?? 0) }
        currentValue = valued.reduce(0) { $0 + ($1.currentValue ?? 0) }
        profit = currentValue - invested
        profitPercent = HoldingRow.percent(of: profit, in: invested)
        valuedCount = valued.count
        count = rows.count
    }
}

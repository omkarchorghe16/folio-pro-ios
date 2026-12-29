import Foundation

/// How much the holdings moved since the previous close, over the holdings that have a quantity, a price and a day percent.
public struct DayChange: Equatable, Sendable {
    public let amount: Double
    public let percent: Double

    /// Nil when no holding has all three.
    public init?(rows: [HoldingRow]) {
        var now = 0.0, before = 0.0
        for row in rows {
            guard let value = row.currentValue, let percent = row.dayChangePercent, percent > -100 else { continue }
            now += value
            before += value / (1 + percent / 100)
        }
        guard before > 0 else { return nil }
        amount = now - before
        percent = (now - before) / before * 100
    }
}

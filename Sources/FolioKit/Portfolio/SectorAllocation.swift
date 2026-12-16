import Foundation

/// Money that was put in, or what it is worth now.
public enum AllocationBasis: String, CaseIterable, Identifiable, Sendable {
    case currentValue = "Current value"
    case invested = "Invested"

    public var id: String { rawValue }
}

public struct SectorHoldingShare: Equatable, Identifiable, Sendable {
    public let symbol: String
    public let name: String
    public let amount: Double
    /// Percent of the market's total.
    public let share: Double

    public var id: String { symbol }
}

public struct SectorSlice: Equatable, Identifiable, Sendable {
    public let name: String
    public let amount: Double
    public let share: Double
    /// Largest first.
    public let holdings: [SectorHoldingShare]

    public var id: String { name }
}

/// How the stock holdings of one market divide over the sectors the user picked (as the web app's sector allocation).
public struct SectorAllocation: Equatable, Sendable {
    public static let noSector = "No sector"

    public let total: Double
    public let holdingCount: Int
    /// Largest first.
    public let slices: [SectorSlice]
    /// Symbols without an amount, because the quantity (or, for the current value, the price) is missing.
    public let leftOut: [String]

    public init(rows: [HoldingRow], basis: AllocationBasis) {
        func amount(_ row: HoldingRow) -> Double? { basis == .invested ? row.invested : row.currentValue }
        let counted = rows.filter { amount($0) != nil }
        let total = counted.reduce(0) { $0 + (amount($1) ?? 0) }
        func share(_ value: Double) -> Double { total == 0 ? 0 : value / total * 100 }

        var bySector: [String: [HoldingRow]] = [:]
        for row in counted {
            let sector = row.holding.sector?.trimmingCharacters(in: .whitespaces)
            bySector[sector?.isEmpty == false ? sector! : Self.noSector, default: []].append(row)
        }
        slices = bySector.map { name, sectorRows in
            let holdings = sectorRows.map { row in
                SectorHoldingShare(symbol: row.holding.symbol, name: row.holding.name,
                                   amount: amount(row) ?? 0, share: share(amount(row) ?? 0))
            }.sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.symbol < $1.symbol }
            let sum = holdings.reduce(0) { $0 + $1.amount }
            return SectorSlice(name: name, amount: sum, share: share(sum), holdings: holdings)
        }.sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.name < $1.name }
        self.total = total
        holdingCount = counted.count
        leftOut = rows.filter { amount($0) == nil }.map(\.holding.symbol)
    }
}

import Foundation

/// A sale with what the sold units had cost and earned.
public struct SoldFund: Equatable, Identifiable, Sendable {
    public let sale: FundSale
    /// Nil when some of the units were never entered as bought.
    public let cost: Double?
    public let gain: FundGain
    /// Percent per year; nil when held for less than a year, or when a date is not known.
    public let yearlyReturn: Double?
    /// The first and last day the sold units were bought; nil when a date is not known.
    public let boughtFrom: String?
    public let boughtUntil: String?
    /// The sold units by the day they were bought, as far as known.
    public let lots: [UnitLot]
    public var id: Int { sale.id }

    fileprivate init(sale: FundSale, lots: [UnitLot], isComplete: Bool) {
        self.sale = sale
        self.lots = lots
        let cost = isComplete ? lots.sum(\.amount) : nil
        self.cost = cost
        gain = FundGain(value: cost == nil ? nil : sale.amount, cost: cost ?? 0)
        let dates = lots.compactMap(\.date)
        let hasDates = isComplete && dates.count == lots.count
        yearlyReturn = hasDates ? FundGain.yearlyReturn(of: lots, value: sale.amount, on: sale.saleDate) : nil
        boughtFrom = hasDates ? dates.first : nil
        boughtUntil = hasDates ? dates.last : nil
    }
}

public struct FundSalesTotals: Equatable, Sendable {
    public let sales: Int
    /// Of the sales whose cost is known, like the profit.
    public let cost: Double?
    public let received: Double?
    public let gain: FundGain
    /// Received for sales whose cost is not known.
    public let withoutCost: Double

    init(_ sold: [SoldFund] = []) {
        let known = sold.filter { $0.cost != nil }
        sales = sold.count
        cost = known.isEmpty ? nil : known.sum { $0.cost ?? 0 }
        received = known.isEmpty ? nil : known.sum(\.sale.amount)
        gain = FundGain(value: received, cost: cost ?? 0)
        withoutCost = sold.sum { $0.cost == nil ? $0.sale.amount : 0 }
    }
}

/// Matches the person's sales to what they bought, oldest units first, as Indian tax rules do. The rules are those of the web app's
/// `fund-sales.ts`; change both together.
enum FundSales {
    /// Units have 4 decimals and SIP units are an estimate, so less than this is nothing.
    static let noUnits = 0.001
    private static let noMoney = 0.005

    /// What is left of each entry, and what became of each sale (newest first).
    static func apply(_ sales: [FundSale], to entries: [FundEntry], today: String) -> (held: [FundEntry], sold: [SoldFund]) {
        // A purchase without a date counts as the oldest.
        var left = entries.flatMap { entry in entry.lots.map { (lot: $0, key: entry.purchase.planKey, entry: entry.id) } }
            .ordered { ($0.lot.date ?? "") < ($1.lot.date ?? "") }
        let sold = sales.sorted { ($0.saleDate, $0.id) < ($1.saleDate, $1.id) }.map { sale in
            var taken: [UnitLot] = []
            var missing = sale.units
            for index in left.indices where missing >= noUnits {
                let (lot, key, _) = left[index]
                guard lot.units > 0, key == sale.planKey, (lot.date ?? "") <= sale.saleDate else { continue }
                let units = min(lot.units, missing)
                let amount = lot.amount * units / lot.units
                taken.append(UnitLot(date: lot.date, amount: amount, units: units))
                left[index].lot.units -= units
                left[index].lot.amount -= amount
                missing -= units
            }
            return SoldFund(sale: sale, lots: taken, isComplete: missing < noUnits)
        }
        let held = entries.map { entry in rest(of: entry, lots: left.filter { $0.entry == entry.id }.map(\.lot)) }
            .filter { $0.soldUnits == 0 || !isGone($0) || $0.purchase.isRunningSip(today: today) }
        return (held, sold.reversed())
    }

    private static func rest(of entry: FundEntry, lots: [UnitLot]) -> FundEntry {
        let units = lots.sum(\.units)
        let soldUnits = (entry.units ?? 0) - units
        guard soldUnits >= noUnits else { return entry }
        var rest = entry
        rest.valuedInvested = lots.sum(\.amount)
        rest.invested = entry.invested - entry.valuedInvested + rest.valuedInvested
        rest.units = units < noUnits ? 0 : units
        rest.lots = lots.filter { $0.units >= noUnits }
        rest.soldUnits = soldUnits
        return rest
    }

    /// Nothing left, and no money whose units are not known.
    private static func isGone(_ entry: FundEntry) -> Bool {
        (entry.units ?? 0) == 0 && entry.invested - entry.valuedInvested < noMoney
    }

    /// How many units of one plan can be sold on a day. `entries`: as bought. `otherSales`: all but the one being changed; a later
    /// sale must still find its units.
    static func availableUnits(_ entries: [FundEntry], otherSales: [FundSale], key: String, on saleDate: String) -> Double {
        let lots = entries.filter { $0.purchase.planKey == key }.flatMap(\.lots)
        let sales = otherSales.filter { $0.planKey == key }
        func left(on day: String) -> Double {
            lots.sum { ($0.date ?? "") <= day ? $0.units : 0 } - sales.sum { $0.saleDate <= day ? $0.units : 0 }
        }
        let days = [saleDate] + sales.map(\.saleDate).filter { $0 > saleDate }
        let units = days.map(left).min() ?? 0
        return units < noUnits ? 0 : units
    }
}

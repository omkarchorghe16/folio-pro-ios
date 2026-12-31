import Foundation

/// Profit of a value against its cost, and the yearly return.
public struct FundGain: Equatable, Sendable {
    public let profit: Double?
    public let profitPercent: Double?

    init(value: Double?, cost: Double) {
        profit = value.map { $0 - cost }
        profitPercent = cost == 0 ? nil : profit.map { $0 / cost * 100 }
    }

    /// Percent per year (XIRR): the one yearly rate at which the purchases would have grown to `value`. Nil when a date is not known,
    /// when the first purchase is less than a year old (a few good weeks would turn into a huge yearly figure), and when no rate fits.
    static func yearlyReturn(of lots: [UnitLot], value: Double?, on valueDate: String?) -> Double? {
        guard let value, value != 0, let valueDate, !lots.isEmpty else { return nil }
        var flows: [(amount: Double, years: Double)] = []
        for lot in lots {
            guard let date = lot.date, let days = FundDay.days(from: date, to: valueDate) else { return nil }
            // A purchase newer than the NAV counts as made on the day of the value.
            flows.append((lot.amount, max(0, days / 365)))
        }
        guard flows.contains(where: { $0.years >= 1 }) else { return nil }
        // What the purchases would be worth at a rate only rises with the rate, so halving the range always finds the answer.
        func worth(at rate: Double) -> Double { flows.sum { $0.amount * pow(1 + rate, $0.years) } }
        var low = -1.0, high = 1.0
        while worth(at: high) < value && high < 1e6 { high *= 2 }
        if worth(at: low) > value || worth(at: high) < value { return nil }
        for _ in 0..<100 {
            let middle = (low + high) / 2
            if worth(at: middle) < value { low = middle } else { high = middle }
        }
        return (low + high) / 2 * 100
    }
}

/// All entries of one plan of one fund, without what was sold.
public struct FundPosition: Equatable, Identifiable, Sendable {
    public let plan: FundPlanRef
    /// Nil while its details are not loaded.
    public let fund: FundDetail?
    /// Newest first.
    public let entries: [FundEntry]
    public let invested: Double
    /// Of the entries with units; nil when none has them.
    public let units: Double?
    /// What those units cost; value and profit are about these only.
    public let valuedInvested: Double
    public let currentValue: Double?
    public let gain: FundGain
    public let yearlyReturn: Double?
    public var id: String { plan.key }
    public var name: String { plan.name }

    init(entries: [FundEntry], fund: FundDetail?) {
        let first = entries[0].purchase
        let withUnits = entries.filter { $0.units != nil }
        let latest = fund?.latestNav(of: first.planType)
        plan = FundPlanRef(schemeCode: first.schemeCode, plan: first.planType, name: fund?.name ?? first.fundName,
                           nav: latest?.nav, navDate: latest?.date)
        self.fund = fund
        self.entries = entries
        invested = entries.sum(\.invested)
        units = withUnits.isEmpty ? nil : withUnits.sum { $0.units ?? 0 }
        currentValue = units.flatMap { units in latest.map { units * $0.nav } }
        valuedInvested = currentValue == nil ? 0 : withUnits.sum(\.valuedInvested)
        gain = FundGain(value: currentValue, cost: valuedInvested)
        yearlyReturn = FundGain.yearlyReturn(of: withUnits.flatMap(\.lots), value: currentValue, on: latest?.date)
    }

    /// Largest invested first.
    static func all(_ entries: [FundEntry], funds: [String: FundDetail]) -> [FundPosition] {
        var keys: [String] = []
        for entry in entries where !keys.contains(entry.purchase.planKey) { keys.append(entry.purchase.planKey) }
        let byKey = Dictionary(grouping: entries, by: \.purchase.planKey)
        return keys.compactMap { byKey[$0] }.map { FundPosition(entries: $0, fund: funds[$0[0].purchase.schemeCode]) }
            .ordered { $0.invested > $1.invested }
    }
}

public struct FundTotals: Equatable, Sendable {
    public let invested: Double
    /// Nil when no purchase can be valued.
    public let currentValue: Double?
    public let valuedInvested: Double
    public let gain: FundGain
    public let yearlyReturn: Double?
    /// Invested in units or funds without a known value.
    public var notValued: Double { invested - valuedInvested }

    init(_ positions: [FundPosition] = []) {
        let valued = positions.filter { $0.currentValue != nil }
        invested = positions.sum(\.invested)
        currentValue = valued.isEmpty ? nil : valued.sum { $0.currentValue ?? 0 }
        valuedInvested = valued.sum(\.valuedInvested)
        gain = FundGain(value: currentValue, cost: valuedInvested)
        // NAVs of different funds can be a day or so apart; the newest date stands for all.
        yearlyReturn = FundGain.yearlyReturn(of: valued.flatMap(\.entries).filter { $0.units != nil }.flatMap(\.lots), value: currentValue,
                                             on: valued.compactMap(\.plan.navDate).max())
    }
}

extension FundDetail {
    /// The fund itself is its Direct plan.
    func latestNav(of plan: FundPlan) -> (nav: Double, date: String?)? {
        let (nav, date) = plan == .direct ? (nav, navDate) : (regularPlan?.nav, regularPlan?.navDate)
        return nav.flatMap { $0 == 0 ? nil : ($0, date) }
    }

    var regularPlan: Plan? { plans?.first { $0.planType?.uppercased() == FundPlan.regular.rawValue } }
}

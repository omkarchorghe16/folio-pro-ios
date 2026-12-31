import Foundation

/// Units bought on one day and what they cost.
public struct UnitLot: Equatable, Sendable {
    /// Nil when not known.
    public var date: String?
    public var amount: Double
    public var units: Double
}

/// What one saved entry (a lump sum or a SIP) comes to, from what the person typed and past NAVs. The rules are those of the web
/// app's `mf-entry.ts`; change both together.
public struct FundEntry: Equatable, Identifiable, Sendable {
    public let purchase: FundPurchase
    public internal(set) var invested: Double
    /// Nil when not known.
    public internal(set) var units: Double?
    /// What those units cost.
    public internal(set) var valuedInvested: Double
    /// The units by the day they were bought; they add up to `units` and `valuedInvested`.
    public internal(set) var lots: [UnitLot]
    /// Taken off the figures above, because they were sold.
    public internal(set) var soldUnits = 0.0
    /// Some units come from past NAVs and not from the person.
    public let isEstimated: Bool
    /// The last SIP instalment counted.
    public let countedUntil: String?
    public var id: Int { purchase.id }
}

/// A SIP instalment; units are nil when past NAVs cannot be read.
private struct Due {
    let date: String
    let amount: Double
    let units: Double?
}

/// Nil for a missing value and for 0, which means the same here.
private func known(_ value: Double?) -> Double? { value == 0 ? nil : value }

extension FundPurchase {
    /// What to ask the server for this entry; nil when it needs no past NAV or lacks a date or amount for it.
    var instalmentQuery: InstalmentQuery? {
        if investmentType == .sip {
            guard let start = firstDue, let monthly = known(sipAmount) else { return nil }
            return InstalmentQuery(schemeCode: schemeCode, plan: planType, amount: monthly, startDate: start, endDate: sipEndDate)
        }
        guard let day = purchaseDate, known(units) == nil, let amount = known(amount) else { return nil }
        return InstalmentQuery(schemeCode: schemeCode, plan: planType, amount: amount, startDate: day, endDate: day)
    }

    /// Without a start date the months are counted from the day of the totals, whose own instalment is part of them.
    private var firstDue: String? { purchaseDate ?? totalsDate }

    public func isRunningSip(today: String) -> Bool {
        investmentType == .sip && known(sipAmount) != nil && (sipEndDate.map { $0 >= today } ?? true)
    }

    /// "SIP of ₹5,000 a month since 5 Jan 2026" and the like.
    public func label(today: String, money: (Double) -> String = { FundFormat.money($0) }) -> String {
        if investmentType == .sip {
            var text = known(sipAmount).map { "SIP of \(money($0)) a month" } ?? "SIP"
            if let purchaseDate { text += " since \(FundDay.shown(purchaseDate))" }
            if let sipEndDate, !isRunningSip(today: today) { text += " until \(FundDay.shown(sipEndDate))" }
            return text
        }
        return (investmentType == .lumpSum ? "Lump sum" : "Purchase") + " of \(money(amount ?? 0))"
            + (purchaseDate.map { " on \(FundDay.shown($0))" } ?? "")
    }

    /// `instalments`: the answer to `instalmentQuery`; nil when there is none.
    func entry(instalments: [FundInstalment]?, today: String) -> FundEntry {
        investmentType == .sip ? sipEntry(instalments, today) : lumpSumEntry(instalments)
    }

    private func lumpSumEntry(_ instalments: [FundInstalment]?) -> FundEntry {
        let invested = amount ?? 0
        let bought = units ?? instalments?.first?.units
        return FundEntry(purchase: self, invested: invested, units: bought, valuedInvested: bought == nil ? 0 : invested,
                         lots: bought.map { [UnitLot(date: purchaseDate, amount: invested, units: $0)] } ?? [],
                         isEstimated: bought != nil && known(units) == nil, countedUntil: nil)
    }

    private func sipEntry(_ instalments: [FundInstalment]?, _ today: String) -> FundEntry {
        let dues = instalments?.map { Due(date: $0.date, amount: $0.amount, units: $0.units) } ?? duesWithoutNav(today)
        let before = purchaseDate == nil ? [] : dues.filter { due in totalsDate.map { due.date <= $0 } ?? false }
        let later = dues.filter { due in totalsDate.map { due.date > $0 } ?? true }
        let totals = statedTotals(before)
        let bought = later.compactMap { due in due.units.map { UnitLot(date: due.date, amount: due.amount, units: $0) } }
        let stated = totals.units.map { spread(totals.amount, $0, before) } ?? []
        return FundEntry(
            purchase: self,
            invested: totals.amount + later.sum(\.amount),
            units: totals.units == nil && bought.isEmpty ? nil : (totals.units ?? 0) + bought.sum(\.units),
            valuedInvested: (totals.units == nil ? 0 : totals.amount) + bought.sum(\.amount),
            lots: stated + bought,
            isEstimated: !bought.isEmpty || (totals.units != nil && known(units) == nil),
            countedUntil: dues.last?.date ?? totalsDate)
    }

    /// The totals up to `totalsDate`. When only one of the two is given, the other follows from the average price of those months.
    private func statedTotals(_ before: [Due]) -> (amount: Double, units: Double?) {
        let paid = before.sum(\.amount)
        let bought = unitsOf(before)
        if let amount = known(amount) {
            return (amount, units ?? (bought > 0 ? bought * amount / paid : nil))
        }
        if let units = known(units), bought > 0 { return (paid * units / bought, units) }
        return (paid, units)
    }

    /// The person's own totals, over the months in which they were paid; one lot without a date when those are not known.
    private func spread(_ amount: Double, _ units: Double, _ before: [Due]) -> [UnitLot] {
        let paid = before.sum(\.amount)
        guard paid > 0 else { return [UnitLot(date: nil, amount: amount, units: units)] }
        let bought = unitsOf(before)
        return before.map { due in
            UnitLot(date: due.date, amount: amount * due.amount / paid,
                    units: units * (bought > 0 ? (due.units ?? 0) / bought : due.amount / paid))
        }
    }

    /// 0 when the units of a month are not known.
    private func unitsOf(_ dues: [Due]) -> Double {
        dues.allSatisfy { $0.units != nil } ? dues.sum { $0.units ?? 0 } : 0
    }

    /// The months that have passed, so that the amount invested is right also while past NAVs cannot be read.
    private func duesWithoutNav(_ today: String) -> [Due] {
        guard let start = firstDue, let monthly = known(sipAmount) else { return [] }
        return FundDay.monthly(from: start, until: min(sipEndDate ?? today, today)).map { Due(date: $0, amount: monthly, units: nil) }
    }
}

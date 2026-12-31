import Foundation

/// A habit that costs money in mutual funds, found in what the person holds and sold. Facts to look at, not advice.
public struct FundPattern: Equatable, Identifiable, Sendable {
    /// watch: worth a look. fine: nothing stands out. unknown: nothing to judge yet.
    public enum Tone: Sendable { case watch, fine, unknown }

    public struct Row: Equatable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let detail: String
        public let value: String
        /// Good or bad for the person; 0 is neither.
        public let sign: Double
    }

    public let title: String
    public let tone: Tone
    public let finding: String
    public let rows: [Row]
    /// How to read it.
    public let note: String
    public var id: String { title }
}

/// The rules and limits are those of the web app's `fund-patterns.ts`; change both together.
struct FundPatterns {
    let positions: [FundPosition]
    let sold: [SoldFund]
    let funds: [String: FundDetail]
    let pairs: [FundPair]
    /// How to write an amount in rupees (masked while amounts are hidden).
    let money: (Double) -> String

    /// Smaller differences than these are noise.
    private static let missedGainPercent = 5.0
    private static let behindPoints = 1.0
    private static let alikePercent = 50.0
    /// Categories whose funds differ on purpose, such as two themes, so neither their number nor their average says much.
    private static let mixedCategories = ["equity-sectoral", "equity-thematic", "equity-international", "debt-target-maturity",
                                          "debt-others", "other-other"]

    var all: [FundPattern] { [soldTooEarly, againstSimilarFunds, shortHolds, tooMuchOfTheSame, yearlyCost] }

    private var soldTooEarly: FundPattern {
        let later = sold.compactMap { one -> (sale: FundSale, day: String, worth: Double)? in
            guard let latest = funds[one.sale.schemeCode]?.latestNav(of: one.sale.planType), let day = latest.date,
                  day > one.sale.saleDate else { return nil }
            return (one.sale, day, one.sale.units * latest.nav)
        }
        let missed = later.sum { $0.worth - $0.sale.amount }
        let tone: FundPattern.Tone
        let finding: String
        if later.isEmpty {
            (tone, finding) = (.unknown, sold.isEmpty ? "You have not sold a fund yet." : "No newer NAV than your sales yet.")
        } else if missed > later.sum(\.sale.amount) * Self.missedGainPercent / 100 {
            (tone, finding) = (.watch, "Units you sold would be worth \(money(missed)) more now.")
        } else {
            (tone, finding) = (.fine, missed > 0 ? "What you sold has hardly gained since." : "What you sold is worth \(money(-missed)) less now.")
        }
        let rows = later.map { sale, day, worth in
            FundPattern.Row(id: "\(sale.id)", name: sale.fundName,
                            detail: "Sold on \(FundDay.shown(sale.saleDate)) for \(money(sale.amount)); worth \(money(worth)) on \(FundDay.shown(day))",
                            value: signed(sale.amount - worth), sign: sale.amount - worth)
        }
        return FundPattern(title: "Sold too early?", tone: tone, finding: finding, rows: rows.ordered { $0.sign < $1.sign },
                           note: "What the same units would be worth now. It does not count what you did with the money since.")
    }

    private struct Compared {
        let position: FundPosition
        let period: String
        let own: Double
        let average: Double
        let isMixed: Bool
        var ahead: Double { own - average }
    }

    private var againstSimilarFunds: FundPattern {
        let compared = positions.compactMap(compare).ordered { $0.ahead < $1.ahead }
        let judged = compared.filter { !$0.isMixed }
        let behind = judged.count { $0.ahead <= -Self.behindPoints }
        let finding = judged.isEmpty ? "No category average to compare with yet."
            : behind == 0 ? "Your funds keep up with the average of their categories."
            : "\(behind) of \(plural(judged.count, "fund")) returned less than the average of \(behind == 1 ? "its" : "their") category."
        return FundPattern(
            title: "Against similar funds", tone: judged.isEmpty ? .unknown : behind == 0 ? .fine : .watch, finding: finding,
            rows: compared.map { one in
                let mixed = one.isMixed ? ". Funds of this category differ a lot, so it is not counted" : ""
                return FundPattern.Row(
                    id: one.position.id, name: one.position.name,
                    detail: "\(one.period): \(FundFormat.share(one.own)), category \(FundFormat.share(one.average))\(mixed)",
                    value: (one.ahead > 0 ? "+" : "") + String(format: "%.1f points", one.ahead),
                    sign: abs(one.ahead) < Self.behindPoints || one.isMixed ? 0 : one.ahead)
            },
            note: "The fund's own published return, not yours, which depends on when you bought. One weak year says little; look at three.")
    }

    /// Over three years when known, or else over one.
    private func compare(_ position: FundPosition) -> Compared? {
        guard let fund = position.fund else { return nil }
        let isRegular = position.plan.plan == .regular
        let (year, three) = isRegular ? (fund.regularPlan?.return1y, fund.regularPlan?.return3y) : (fund.returns?.return1y, fund.returns?.return3y)
        if let three, let average = fund.returns?.categoryReturn3y {
            return Compared(position: position, period: "Per year over 3 years", own: three, average: average, isMixed: isMixed(fund))
        }
        guard let year, let average = fund.returns?.categoryReturn1y else { return nil }
        return Compared(position: position, period: "Over 1 year", own: year, average: average, isMixed: isMixed(fund))
    }

    private var shortHolds: FundPattern {
        // Short holds are what debt funds are for.
        let judged = sold.filter { one in funds[one.sale.schemeCode]?.category?.group != "Debt" && one.lots.contains { $0.date != nil } }
        let short = judged.compactMap { one -> (sale: FundSale, amount: Double, percent: Double)? in
            let units = one.lots.sum { lot in lot.date.map { one.sale.saleDate <= FundDay.yearAfter($0) } == true ? lot.units : 0 }
            return units == 0 ? nil : (one.sale, one.sale.amount * units / one.sale.units, units / one.sale.units * 100)
        }
        let finding = judged.isEmpty ? "No sale with known purchase dates to judge yet."
            : short.isEmpty ? "Every unit you sold was held for more than a year."
            : "\(short.count) of \(plural(judged.count, "sale")) included units held for a year or less."
        return FundPattern(
            title: "Short holds", tone: judged.isEmpty ? .unknown : short.isEmpty ? .fine : .watch, finding: finding,
            rows: short.ordered { $0.amount > $1.amount }.map { sale, amount, percent in
                let load = funds[sale.schemeCode]?.exitLoad?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return FundPattern.Row(
                    id: "\(sale.id)", name: sale.fundName,
                    detail: "\(FundFormat.share(percent)) of the units sold on \(FundDay.shown(sale.saleDate))"
                        + (load.isEmpty || load.lowercased() == "nil" ? "" : ". \(load)"),
                    value: money(amount), sign: 0)
            },
            note: "Gains on equity funds held for a year or less are taxed at a higher rate, and an exit load may apply. The exit load "
                + "shown is the one of today. Debt funds are left out.")
    }

    private var tooMuchOfTheSame: FundPattern {
        var categories: [(key: String, name: String, funds: [(code: String, name: String)])] = []
        // A running SIP whose units are all sold has nothing invested now.
        for position in positions where position.invested > 0 {
            guard let fund = position.fund, let category = fund.category, let key = category.key, !isMixed(fund) else { continue }
            let own = (code: position.plan.schemeCode, name: position.name)
            if let place = categories.firstIndex(where: { $0.key == key }) {
                if !categories[place].funds.contains(where: { $0.code == own.code }) { categories[place].funds.append(own) }
            } else {
                categories.append((key, [category.group, category.name].compactMap { $0 }.joined(separator: ": "), [own]))
            }
        }
        let crowded = categories.filter { $0.funds.count > 1 }.ordered { $0.funds.count > $1.funds.count }
        let alike = pairs.filter { $0.overlap >= Self.alikePercent }
        let findings = [
            crowded.isEmpty ? nil : "\(crowded.count) \(crowded.count == 1 ? "category" : "categories") with more than one fund",
            alike.isEmpty ? nil : "\(plural(alike.count, "pair")) of funds with mostly the same companies",
        ].compactMap { $0 }
        let hasTwo = Set(positions.map(\.plan.schemeCode)).count > 1
        return FundPattern(
            title: "Too much of the same", tone: !hasTwo ? .unknown : findings.isEmpty ? .fine : .watch,
            finding: !hasTwo ? "Shown when you hold two or more funds."
                : findings.isEmpty ? "Your funds are of different categories and hold different companies."
                : "You have \(findings.joined(separator: " and ")).",
            rows: crowded.map { key, name, funds in
                FundPattern.Row(id: key, name: name, detail: funds.map(\.name).joined(separator: ", "), value: "\(funds.count) funds", sign: 0)
            } + alike.map {
                FundPattern.Row(id: $0.key, name: $0.first, detail: "and \($0.second)", value: "\(FundFormat.share($0.overlap)) the same", sign: 0)
            },
            note: "Two such funds rise and fall together, so the second adds little safety. A pair is listed from \(Int(Self.alikePercent))% "
                + "the same. Sectoral, thematic and international funds of one category are not counted, because they differ.")
    }

    private struct Cost {
        let position: FundPosition
        let value: Double
        let ratio: Double
        /// What the Regular plan costs on top of the Direct one.
        let extraRatio: Double
        var cost: Double { value * ratio / 100 }
        var extra: Double { value * extraRatio / 100 }
    }

    private var yearlyCost: FundPattern {
        let costs = positions.compactMap { position -> Cost? in
            let isRegular = position.plan.plan == .regular
            guard let value = position.currentValue, value != 0,
                  let ratio = isRegular ? position.fund?.regularPlan?.expenseRatio : position.fund?.expenseRatio else { return nil }
            let extra = isRegular ? position.fund?.expenseRatio.map { max(0, ratio - $0) } ?? 0 : 0
            return Cost(position: position, value: value, ratio: ratio, extraRatio: extra)
        }.ordered { $0.cost > $1.cost }
        let total = costs.sum(\.cost), extra = costs.sum(\.extra)
        let average = costs.isEmpty ? 0 : total / costs.sum(\.value) * 100
        let left = positions.count { $0.invested > 0 } - costs.count
        return FundPattern(
            title: "Yearly cost", tone: costs.isEmpty ? .unknown : extra > 0 ? .watch : .fine,
            finding: costs.isEmpty ? "No fund with a value and an expense ratio yet."
                : "About \(money(total)) a year, \(String(format: "%.2f%%", average)) of the value."
                + (extra > 0 ? " \(money(extra)) of it is for Regular plans." : ""),
            rows: costs.map { one in
                FundPattern.Row(id: one.position.id, name: one.position.name,
                                detail: "\(String(format: "%.2f%%", one.ratio)) of \(money(one.value))"
                                    + (one.extra > 0 ? ". The Direct plan would cost \(money(one.extra)) less" : ""),
                                value: money(one.cost), sign: one.extra > 0 ? -1 : 0)
            },
            note: "The NAV already has these costs taken off, so you never see them as a payment. Moving to a Direct plan counts as a sale, "
                + "with tax and exit load."
                + (left > 0 ? " Left out, because their value or ratio is not known: \(plural(left, "fund"))." : ""))
    }

    private func isMixed(_ fund: FundDetail) -> Bool { fund.category?.key.map(Self.mixedCategories.contains) ?? false }

    private func signed(_ amount: Double) -> String { (amount > 0 ? "+" : amount < 0 ? "-" : "") + money(abs(amount)) }

    private func plural(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }
}

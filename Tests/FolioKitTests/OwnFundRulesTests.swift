import Foundation
import Testing
@testable import FolioKit

// The same cases, with the same figures, as the web app's mf-entry, fund-sales, fund-yearly-return, fund-patterns and
// mf-purchase-form specs.

private let entryDay = "2026-04-10"
private let today = "2026-12-24"

private func bought(_ date: String, _ units: Double, _ amount: Double = 1000) -> FundInstalment {
    FundInstalment(date: date, navDate: date, nav: amount / units, amount: amount, units: units)
}

private func purchase(_ id: Int = 1, code: String = "1", plan: FundPlan = .direct, type: FundInvestmentType? = nil, date: String? = nil,
                      amount: Double? = nil, units: Double? = nil, sip: Double? = nil, end: String? = nil, totals: String? = nil) -> FundPurchase {
    FundPurchase(id: id, schemeCode: code, fundName: "Fund \(code)", planType: plan, investmentType: type, purchaseDate: date, amount: amount,
                 units: units, sipAmount: sip, sipEndDate: end, totalsDate: totals)
}

private func lump(_ id: Int, _ date: String?, _ amount: Double, _ units: Double?, code: String = "1", plan: FundPlan = .direct) -> FundEntry {
    purchase(id, code: code, plan: plan, date: date, amount: amount, units: units).entry(instalments: nil, today: today)
}

private func sale(_ id: Int, _ date: String, _ units: Double, _ amount: Double, code: String = "1") -> FundSale {
    FundSale(id: id, schemeCode: code, fundName: "Fund \(code)", planType: .direct, saleDate: date, units: units, amount: amount)
}

struct FundEntryTests {
    private let months = [bought("2026-01-05", 100), bought("2026-02-05", 50), bought("2026-03-05", 40), bought("2026-04-05", 25)]
    private func sip(date: String? = "2026-01-05", amount: Double? = nil, units: Double? = nil, end: String? = nil, totals: String? = nil) -> FundPurchase {
        purchase(type: .sip, date: date, amount: amount, units: units, sip: 1000, end: end, totals: totals)
    }

    @Test func addsUpTheInstalmentsOfARunningSip() {
        let entry = sip().entry(instalments: months, today: entryDay)
        #expect(entry.invested == 4000 && entry.units == 215 && entry.valuedInvested == 4000 && entry.isEstimated)
        #expect(entry.countedUntil == "2026-04-05" && entry.lots.count == 4)
    }

    @Test func takesTheTotalsOfAStatementAndAddsOnlyTheLaterMonths() {
        let entry = sip(amount: 2100, units: 160, totals: "2026-02-20").entry(instalments: months, today: entryDay)
        #expect(entry.invested == 4100 && entry.units == 225 && entry.valuedInvested == 4100)
        #expect(entry.lots.map(\.amount) == [1050, 1050, 1000, 1000])
        #expect(entry.lots.map { $0.units.rounded() } == [107, 53, 40, 25])
    }

    @Test func worksOutTheMissingOneOfAmountAndUnits() {
        let two = Array(months.prefix(2))
        #expect(sip(amount: 1000, totals: "2026-02-20").entry(instalments: two, today: entryDay).units == 75)
        #expect(sip(units: 300, totals: "2026-02-20").entry(instalments: two, today: entryDay).invested == 4000)
    }

    @Test func goesOnFromTheDayOfTheTotalsWhenTheStartIsNotKnown() {
        let saved = sip(date: nil, amount: 9000, units: 600, totals: "2026-03-05")
        #expect(saved.instalmentQuery == InstalmentQuery(schemeCode: "1", plan: .direct, amount: 1000, startDate: "2026-03-05", endDate: nil))
        let entry = saved.entry(instalments: Array(months.suffix(2)), today: entryDay)
        #expect(entry.invested == 10_000 && entry.units == 625 && entry.lots.map(\.date) == [nil, "2026-04-05"])
    }

    @Test func stillKnowsWhatWasInvestedWithoutPastNavs() {
        let monthEnds = sip(date: "2026-01-31").entry(instalments: nil, today: entryDay)
        #expect(monthEnds.invested == 3000 && monthEnds.units == nil && monthEnds.valuedInvested == 0)
        #expect(FundDay.monthly(from: "2027-11-30", until: "2028-03-01") == ["2027-11-30", "2027-12-30", "2028-01-30", "2028-02-29"])
        #expect(sip(end: "2026-02-05").entry(instalments: nil, today: entryDay).invested == 2000)
        let stated = sip(amount: 2000, units: 150, totals: "2026-02-20").entry(instalments: nil, today: entryDay)
        #expect(stated.invested == 4000 && stated.units == 150 && stated.valuedInvested == 2000)
    }

    @Test func valuesALumpSumWithItsOwnUnitsOrThoseOfItsDay() {
        let own = purchase(date: "2026-01-05", amount: 5000)
        #expect(own.instalmentQuery?.endDate == "2026-01-05")
        let estimated = own.entry(instalments: [bought("2026-01-05", 500, 5000)], today: entryDay)
        #expect(estimated.units == 500 && estimated.isEstimated)
        let typed = purchase(date: "2026-01-05", amount: 5000, units: 490)
        #expect(typed.instalmentQuery == nil && !typed.entry(instalments: nil, today: entryDay).isEstimated)
        let undated = purchase(amount: 5000)
        #expect(undated.instalmentQuery == nil)
        #expect(undated.entry(instalments: nil, today: entryDay).units == nil && undated.entry(instalments: nil, today: entryDay).invested == 5000)
    }

    @Test func namesAnEntry() {
        #expect(sip().label(today: entryDay) == "SIP of ₹1,000 a month since 5 Jan 2026")
        #expect(sip(end: "2026-02-05").label(today: entryDay) == "SIP of ₹1,000 a month since 5 Jan 2026 until 5 Feb 2026")
        #expect(purchase(type: .lumpSum, amount: 900).label(today: entryDay) == "Lump sum of ₹900")
    }
}

struct FundSalesTests {
    private let first = lump(1, "2024-01-10", 1000, 100)
    private let second = lump(2, "2025-06-10", 3000, 100)

    @Test func takesTheOldestUnitsFirst() {
        let (held, sold) = FundSales.apply([sale(1, "2026-01-10", 150, 4500)], to: [second, first], today: today)
        #expect(sold[0].cost == 2500 && sold[0].gain.profit == 2000 && sold[0].gain.profitPercent == 80)
        #expect(sold[0].boughtFrom == "2024-01-10" && sold[0].boughtUntil == "2025-06-10")
        #expect(held.map(\.id) == [2] && held[0].invested == 1500 && held[0].units == 50 && held[0].soldUnits == 50)
        #expect(FundPosition.all(held, funds: [:])[0].units == 50)
    }

    @Test func goesThroughSeveralSalesByDate() throws {
        let (held, sold) = FundSales.apply([sale(1, "2026-02-10", 100, 5000), sale(2, "2025-01-10", 100, 1100)], to: [first, second], today: today)
        #expect(sold.map(\.id) == [1, 2] && sold.map(\.cost) == [3000, 1000] && sold.map(\.gain.profit) == [2000, 100])
        let rate = try #require(sold[1].yearlyReturn)
        #expect(abs(rate - 9.97) < 0.05 && sold[0].yearlyReturn == nil && held.isEmpty)
    }

    @Test func leavesOutLaterUnitsOtherPlansAndOtherFunds() {
        let entries = [second, lump(3, "2024-01-10", 500, 50, plan: .regular), lump(4, "2024-01-10", 500, 50, code: "2")]
        let (held, sold) = FundSales.apply([sale(1, "2025-01-10", 10, 100)], to: entries, today: today)
        #expect(sold[0].cost == nil && sold[0].gain.profit == nil && sold[0].boughtFrom == nil && held == entries)
    }

    @Test func hasACostButNoDatesWhenAPurchaseHasNoDate() {
        let sold = FundSales.apply([sale(1, "2026-01-10", 50, 900)], to: [second, lump(3, nil, 500, 50)], today: today).sold
        #expect(sold[0].cost == 500 && sold[0].gain.profit == 400 && sold[0].boughtFrom == nil && sold[0].yearlyReturn == nil)
    }

    @Test func keepsARunningSipAndMoneyWithoutUnits() {
        let sip = purchase(5, type: .sip, date: "2026-12-01", amount: 1000, units: 100, sip: 1000, totals: today).entry(instalments: nil, today: today)
        let (held, _) = FundSales.apply([sale(1, today, 200, 3000)], to: [sip, first, lump(6, "2024-01-10", 700, nil)], today: today)
        #expect(held.map(\.id) == [5, 6] && held.map(\.invested) == [0, 700] && held.map(\.units) == [0, nil])
    }

    @Test func ignoresTheLastFractionsOfAUnit() throws {
        let (held, sold) = FundSales.apply([sale(1, today, 100, 1200)], to: [lump(1, "2024-01-10", 1000, 100.0004)], today: today)
        let cost = try #require(sold[0].cost)
        #expect(held.isEmpty && abs(cost - 1000) < 0.05)
        #expect(FundSales.apply([sale(1, today, 100.0004, 1200)], to: [first], today: today).sold[0].cost == 1000)
    }

    @Test func knowsHowManyUnitsCanBeSoldOnADay() {
        let later = sale(1, "2026-01-10", 150, 4500)
        func units(_ sales: [FundSale], _ key: String, _ day: String) -> Double {
            FundSales.availableUnits([first, second], otherSales: sales, key: key, on: day)
        }
        #expect(units([], "1-DIRECT", "2023-01-10") == 0 && units([], "1-DIRECT", "2024-06-10") == 100)
        #expect(units([later], "1-DIRECT", "2024-06-10") == 50 && units([later], "1-DIRECT", today) == 50 && units([], "1-REGULAR", today) == 0)
    }

    @Test func addsUpTheSalesWhoseCostIsKnown() {
        let totals = FundSalesTotals(FundSales.apply([sale(1, "2026-01-10", 100, 1500), sale(2, "2026-02-10", 5, 80)], to: [first], today: today).sold)
        #expect(totals.sales == 2 && totals.cost == 1000 && totals.received == 1500 && totals.gain.profitPercent == 50 && totals.withoutCost == 80)
        #expect(FundSalesTotals().gain.profit == nil && FundSalesTotals().cost == nil)
    }
}

struct FundYearlyReturnTests {
    private func rate(_ purchases: [(String?, Double)], _ value: Double?, _ day: String?) -> Double? {
        FundGain.yearlyReturn(of: purchases.map { UnitLot(date: $0.0, amount: $0.1, units: 1) }, value: value, on: day)
    }

    @Test func isTheYearlyRateOfThePurchases() throws {
        #expect(abs((rate([("2024-01-01", 1000)], 1210, "2025-12-31") ?? 0) - 10) < 1e-6)
        #expect(abs((rate([("2025-01-01", 1000)], 800, "2026-01-01") ?? 0) + 20) < 1e-6)
        #expect(abs((rate([("2024-01-01", 1000), ("2024-12-31", 1000)], 2310, "2025-12-31") ?? 0) - 10) < 1e-6)
        #expect(abs((rate([("2025-01-01", 100)], 1100, "2026-01-01") ?? 0) - 1000) < 1e-4)
    }

    @Test func isNotGivenInTheFirstYearOrWhenNoRateFits() {
        #expect(rate([("2025-01-02", 1000)], 1100, "2026-01-01") == nil && rate([("2024-01-01", 1000)], nil, "2026-01-01") == nil)
        #expect(rate([("2024-01-01", 1000)], 1100, nil) == nil && rate([(nil, 1000)], 1100, "2026-01-01") == nil)
        #expect(rate([("2024-01-01", 1000), ("2026-01-01", 500)], 400, "2026-01-01") == nil)
    }
}

struct FundPatternsTests {
    private func fund(_ code: String, category: String = "equity-flexi-cap", group: String = "Equity", own: Double = 12, average: Double? = 12,
                      exitLoad: String = "Nil", holdings: String = "") throws -> [String: FundDetail] {
        let three = average.map { #""return3y":\#(own),"categoryReturn3y":\#($0),"# } ?? ""
        let json = """
        {"name":"Fund \(code)","category":{"key":"\(category)","group":"\(group)","name":"\(category)"},"nav":20,"navDate":"\(today)",
         "expenseRatio":0.5,"exitLoad":"\(exitLoad)","returns":{\(three)"return1y":5,"categoryReturn1y":9},"holdings":[\(holdings)],
         "plans":[{"planType":"Regular","nav":20,"navDate":"\(today)","expenseRatio":1.5,"return3y":\(own - 1)}]}
        """
        return [code: try JSONDecoder().decode(FundDetail.self, from: Data(json.utf8))]
    }

    private func find(_ title: String, _ entries: [FundEntry], _ sales: [FundSale] = [], _ funds: [[String: FundDetail]],
                      _ pairs: [FundPair] = []) throws -> FundPattern {
        let byCode = funds.reduce(into: [:]) { $0.merge($1) { first, _ in first } }
        let (held, sold) = FundSales.apply(sales, to: entries, today: today)
        let patterns = FundPatterns(positions: FundPosition.all(held, funds: byCode), sold: sold, funds: byCode, pairs: pairs) { "₹\(Int($0.rounded()))" }
        return try #require(patterns.all.first { $0.title == title })
    }

    @Test func tellsWhatSoldUnitsWouldBeWorthNow() throws {
        let entries = [lump(1, "2024-01-10", 1000, 100)]
        func pattern(_ amount: Double, _ day: String = "2026-01-10") throws -> FundPattern {
            try find("Sold too early?", entries, [sale(1, day, 50, amount)], [fund("1")])
        }
        #expect(try pattern(800).finding == "Units you sold would be worth ₹200 more now." && pattern(800).tone == .watch)
        #expect(try pattern(800).rows[0].value == "-₹200" && pattern(980).finding == "What you sold has hardly gained since.")
        #expect(try pattern(1100).finding == "What you sold is worth ₹100 less now." && pattern(1100).tone == .fine)
        #expect(try pattern(800, today).tone == .unknown)
        #expect(try find("Sold too early?", entries, [], [fund("1")]).finding == "You have not sold a fund yet.")
    }

    @Test func comparesEachFundWithItsCategory() throws {
        let entries = ["1", "2", "3", "4"].enumerated().map { lump($0, nil, 1000, 100, code: $1, plan: $1 == "4" ? .regular : .direct) }
        let pattern = try find("Against similar funds", entries, [], [
            fund("1", own: 10), fund("2", average: nil), fund("3", category: "equity-thematic", own: 2), fund("4", own: 12.5)])
        #expect(pattern.tone == .watch && pattern.finding == "2 of 3 funds returned less than the average of their category.")
        #expect(pattern.rows.map(\.name) == ["Fund 3", "Fund 2", "Fund 1", "Fund 4"])
        #expect(pattern.rows.map(\.value) == ["-10.0 points", "-4.0 points", "-2.0 points", "-0.5 points"])
        #expect(pattern.rows.map { $0.sign < 0 } == [false, true, true, false])
    }

    @Test func findsUnitsSoldWithinAYearButNotOfDebtFunds() throws {
        let entries = [lump(1, "2024-01-10", 1000, 100), lump(2, "2025-06-10", 1000, 100), lump(3, "2026-06-10", 1000, 100, code: "2")]
        let funds = try [fund("1", exitLoad: "Exit load of 1% within 1 year."), fund("2", category: "debt-liquid", group: "Debt")]
        let debt = sale(2, "2026-07-10", 100, 1000, code: "2")
        let pattern = try find("Short holds", entries, [sale(1, "2026-06-10", 200, 4000), debt], funds)
        #expect(pattern.tone == .watch && pattern.finding == "1 of 1 sale included units held for a year or less.")
        #expect(pattern.rows.map(\.value) == ["₹2000"] && pattern.rows[0].detail.contains("Exit load of 1%"))
        #expect(try find("Short holds", entries, [sale(1, "2026-06-11", 200, 4000)], funds).tone == .fine)
        #expect(try find("Short holds", entries, [debt], funds).tone == .unknown)
    }

    @Test func findsFundsOfOneCategoryAndWithTheSameCompanies() throws {
        let title = "Too much of the same"
        let entries = ["1", "2", "3"].enumerated().map { lump($0, nil, 1000, 100, code: $1) }
        let pairs = [62.0, 49].map { FundPair(key: "1-2-\($0)", first: "Fund 1", second: "Fund 2", overlap: $0) }
        let crowded = try find(title, entries, [], [fund("1"), fund("2"), fund("3", category: "equity-mid-cap")], pairs)
        #expect(crowded.finding == "You have 1 category with more than one fund and 1 pair of funds with mostly the same companies.")
        #expect(crowded.rows.map(\.detail) == ["Fund 1, Fund 2", "and Fund 2"] && crowded.rows.map(\.value) == ["2 funds", "62.0% the same"])
        #expect(try find(title, entries, [], [fund("1"), fund("2", category: "equity-thematic"), fund("3", category: "equity-thematic")]).tone == .fine)
        #expect(try find(title, [lump(1, nil, 1000, 100), lump(2, nil, 1000, 100, plan: .regular)], [], [fund("1")]).tone == .unknown)
    }

    @Test func turnsExpenseRatiosIntoRupees() throws {
        let direct = lump(1, nil, 1000, 100)
        #expect(try find("Yearly cost", [direct], [], [fund("1")]).finding == "About ₹10 a year, 0.50% of the value.")
        let both = try find("Yearly cost", [direct, lump(2, nil, 1000, 100, plan: .regular), lump(3, nil, 1000, 100, code: "9")], [], [fund("1")])
        #expect(both.tone == .watch && both.finding == "About ₹40 a year, 1.00% of the value. ₹20 of it is for Regular plans.")
        #expect(both.rows[0].detail == "1.50% of ₹2000. The Direct plan would cost ₹20 less" && both.note.contains("not known: 1 fund."))
        #expect(try find("Yearly cost", [], [], []).tone == .unknown)
    }

    @Test func pairsShareTheSmallerWeightOfEachCompany() throws {
        func share(_ name: String, _ weight: Double, _ kind: String = "Equity") -> String {
            #"{"companyName":"\#(name)","instrumentName":"\#(kind)","weightPercent":\#(weight)}"#
        }
        let one = try fund("1", holdings: [share("Zomato Ltd.", 5), share("L&T Finance Limited", 4), share("Only Here", 9)].joined(separator: ","))
        let two = try fund("2", holdings: [share("Eternal Limited", 3), share("L & T Finance Ltd", 6), share("Only Here", 9, "Futures")].joined(separator: ","))
        let entries = [lump(1, nil, 1000, 1), lump(2, nil, 900, 1, plan: .regular), lump(3, nil, 800, 1, code: "2")]
        let funds = one.merging(two) { $1 }
        #expect(FundPair.all(FundPosition.all(entries, funds: funds), companies: funds.mapValues { FundCompany.all(of: $0) }).map(\.overlap) == [7])
        #expect(FundCompany.key("The Example Co. Ltd") == "example company")
    }
}

struct FundPurchaseFormTests {
    private func read(nav: Double? = nil, _ change: (inout FundPurchaseForm) -> Void) -> FundPurchaseForm.Reading {
        var form = FundPurchaseForm(plan: .direct, type: nil, purchaseDate: nil, sipEndDate: entryDay)
        change(&form)
        return form.read(today: entryDay, nav: nav, separator: ".")
    }

    @Test func worksOutTheThirdOfAmountUnitsAndPrice() {
        #expect(read { $0.units = "100"; $0.typedPrice = "45.5" }.request?.amount == 4550)
        #expect(read { $0.amount = "4,550"; $0.typedPrice = "45.5" }.request?.units == 100)
        #expect(read { $0.amount = "4550"; $0.units = "100"; $0.typedPrice = "45.49" }.request?.units == 100)
        #expect(read { $0.amount = "4550"; $0.units = "100"; $0.typedPrice = "60" }.problem?.contains("₹6,000") == true)
        #expect(read(nav: 30) { $0.units = "100"; $0.purchaseDate = "2026-01-05" }.request?.amount == 3000)
        #expect(read { $0.units = "100"; $0.purchaseDate = "2026-01-05" }.problem?.contains("Enter the amount invested") == true)
    }

    @Test func aSipNeedsItsStartAndAmountOrItsTotals() {
        let started = read { $0.type = .sip; $0.purchaseDate = "2026-01-05"; $0.sipAmount = "5000" }.request
        #expect(started?.sipAmount == 5000 && started?.amount == nil && started?.totalsDate == nil && started?.sipEndDate == nil)
        let totals = read { $0.type = .sip; $0.amount = "9000" }.request
        #expect(totals?.amount == 9000 && totals?.sipAmount == nil && totals?.totalsDate == entryDay)
        #expect(read { $0.type = .sip; $0.sipAmount = "5000" }.problem?.contains("start date and monthly amount") == true)
    }

    @Test func refusesDatesThatCannotBeAndNumbersItCannotRead() {
        func sip(_ change: (inout FundPurchaseForm) -> Void) -> String {
            read { $0.type = .sip; $0.purchaseDate = "2026-01-05"; $0.sipAmount = "5000"; change(&$0) }.problem ?? ""
        }
        #expect(read { $0.amount = "100"; $0.purchaseDate = "2026-04-11" }.problem?.contains("today or earlier") == true)
        #expect(sip { $0.isRunning = false; $0.sipEndDate = "2026-04-11" }.contains("last instalment"))
        #expect(sip { $0.isRunning = false; $0.sipEndDate = "2025-12-05" }.contains("before the SIP start"))
        #expect(sip { $0.amount = "100"; $0.totalsDate = "2025-12-05" }.contains("before the SIP start"))
        #expect(read { $0.amount = "ten" }.problem?.contains("amount must be a number") == true)
        #expect(read { $0.amount = "100"; $0.units = "0" }.problem?.contains("Units must be") == true)
        #expect(read { $0.typedPrice = "10" }.problem?.contains("enter the units or the amount") == true)
    }
}

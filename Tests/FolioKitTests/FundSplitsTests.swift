import Foundation
import Testing
@testable import FolioKit

// The same cases, with the same figures, as the web app's fund-calculations and fund-overlap specs.

private typealias Holding = (name: String, weight: Double, kind: String)

private func held(_ code: String, _ invested: Double, plan: FundPlan = .direct, units: Double? = nil, category: (String, String, String)? = nil,
                  sectors: [(String, Double)] = [], holdings: [Holding] = [], isLoaded: Bool = true) throws -> FundPosition {
    let (group, key, name) = category ?? ("Equity", "equity-flexi-cap", "Flexi Cap")
    let json: [String: Any] = [
        "name": "Fund \(code)", "nav": 20, "navDate": "2026-12-24", "category": ["group": group, "key": key, "name": name],
        "sectorAllocation": sectors.map { ["name": $0.0, "percent": $0.1] as [String: Any] },
        "holdings": holdings.map { ["companyName": $0.name, "weightPercent": $0.weight, "instrumentName": $0.kind] as [String: Any] },
    ]
    let fund = try JSONDecoder().decode(FundDetail.self, from: JSONSerialization.data(withJSONObject: json))
    let purchase = FundPurchase(id: 1, schemeCode: code, fundName: "Fund \(code)", planType: plan, investmentType: nil, purchaseDate: nil,
                                amount: invested, units: units, sipAmount: nil, sipEndDate: nil, totalsDate: nil)
    return FundPosition(entries: [purchase.entry(instalments: nil, today: "2026-12-24")], fund: isLoaded ? fund : nil)
}

private func share(_ name: String, _ weight: Double, _ kind: String = "Equity") -> Holding { (name, weight, kind) }

private func stock(_ symbol: String, _ name: String, _ invested: Double?, type: String = "STOCK") -> HoldingRow {
    HoldingRow(holding: StockHolding(id: 1, currency: "INR", symbol: symbol, name: name, assetType: type, quantity: invested.map { _ in 1 },
                                     averageCost: invested ?? 1), quote: nil)
}

private func repeated(_ positions: [FundPosition], _ stocks: [HoldingRow] = []) -> [FundSlice] {
    let companies = Dictionary(positions.map { ($0.plan.schemeCode, FundCompany.all(of: $0.fund)) }) { first, _ in first }
    return RepeatedCompanies.all(positions, companies: companies, stocks: stocks, basis: .invested)
}

struct FundSplitsTests {
    @Test func splitsByCategorySizeAndSector() throws {
        let positions = [
            try held("1", 1000, category: ("Equity", "equity-large-cap", "Large Cap"), sectors: [("Financial", 60), ("Technology", 30)]),
            try held("2", 600, category: ("Equity", "equity-small-cap", "Small Cap"), sectors: [("Technology", 100)]),
            try held("3", 400, category: ("Debt", "debt-liquid", "Liquid")),
        ]
        let splits = FundSplits(positions, basis: .invested)
        func shares(_ slices: [FundSlice]) -> [String] { slices.map { "\($0.name) \(Int($0.share.rounded()))" } }
        #expect(shares(splits.byCategory) == ["Equity: Large Cap 50", "Equity: Small Cap 30", "Debt: Liquid 20"])
        #expect(shares(splits.bySize) == ["Large cap 50", "Small cap 30", "Not equity funds 20"])
        // Technology: 30% of 1000 and all of 600. Unexplained: 10% of 1000 and all of 400.
        #expect(shares(splits.bySector) == ["Technology 45", "Financial 30", "\(FundSplits.notBrokenDown) 25"])
        #expect(splits.bySector[0].parts.map(\.amount) == [600, 300] && splits.leftOut.isEmpty)
    }

    @Test func neverShowsMoreThanTheWholeWhenAFundBorrows() throws {
        let slices = FundSplits([try held("1", 1000, sectors: [("Financial", 90), ("Energy", 60), ("Futures", -50)])], basis: .invested).bySector
        #expect(slices.map(\.name) == ["Financial", "Energy"] && slices.map { $0.amount.rounded() } == [600, 400])
    }

    @Test func namesTheFundsWithoutACurrentValue() throws {
        let splits = FundSplits([try held("1", 1000, units: 60), try held("2", 500), try held("3", 400, isLoaded: false)], basis: .currentValue)
        #expect(splits.byCategory.map(\.amount) == [1200] && splits.leftOut == ["Fund 2", "Fund 3"])
        #expect(FundSplits([try held("3", 400, isLoaded: false)], basis: .invested).bySize.map(\.name) == [FundSplits.noCategory])
    }
}

struct RepeatedCompaniesTests {
    @Test func seesOneCompanyBehindDifferentNames() {
        for (one, other) in [("Mahindra & Mahindra Ltd", "MAHINDRA AND MAHINDRA LIMITED"), ("The Federal Bank Ltd", "Federal Bank Ltd."),
                             ("TVS Motor Company Ltd", "TVS Motor Co. Ltd"), ("Zomato Ltd", "Eternal Limited")] {
            #expect(FundCompany.key(one) == FundCompany.key(other))
        }
        #expect(FundCompany.key("Tata Steel Ltd") != FundCompany.key("Tata Power Company Ltd"))
    }

    @Test func listsCompaniesHeldThroughSeveralFundsOrAlsoDirectly() throws {
        let positions = [try held("1", 1000, holdings: [share("Alpha Ltd", 10), share("Beta Ltd", 20), share("Gamma Ltd", 5)]),
                         try held("2", 500, holdings: [share("Alpha Ltd", 10)])]
        let result = repeated(positions, [stock("BETA", "BETA LIMITED", 500), stock("BEES", "Gamma", 100, type: "ETF")])
        #expect(result.map(\.name) == ["BETA LIMITED", "Alpha Ltd"] && result.map(\.amount) == [700, 150] && result.map(\.share) == [35, 7.5])
        #expect(result[0].parts.map(\.name) == ["Your own shares (BETA)", "Fund 1"])
    }

    @Test func bothPlansOfAFundAreOneWay() throws {
        let both = [try held("1", 1000, holdings: [share("Alpha Ltd", 10)]), try held("1", 500, plan: .regular, holdings: [share("Alpha Ltd", 10)])]
        #expect(repeated(both).isEmpty)
        #expect(repeated(both, [stock("ALPHA", "Alpha Ltd", 500)])[0].parts.map(\.amount) == [500, 150])
    }

    @Test func keepsAStockWithoutAQuantityWithNoAmount() throws {
        let company = try #require(repeated([try held("1", 1000, holdings: [share("Beta Ltd", 20)])], [stock("BETA", "Beta Ltd", nil)]).first)
        #expect(company.amount == 200 && company.parts.last?.name == "Your own shares (BETA)")
        #expect(company.parts.last?.amount == nil && company.parts.last?.share == nil)
    }

    @Test func countsSharesOnly() throws {
        let hedged = try held("1", 1000, holdings: [share("Alpha Ltd", 5, "Futures"), share("Alpha Ltd", -5), share("Alpha Ltd", 5, "Debenture")])
        #expect(repeated([hedged, try held("2", 500, holdings: [share("Alpha Ltd", 9)])]).isEmpty)
    }
}

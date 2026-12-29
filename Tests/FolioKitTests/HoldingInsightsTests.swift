import Foundation
import Testing
@testable import FolioKit

private func row(_ symbol: String, type: String = "STOCK", name: String? = nil, sector: String? = nil,
                 quantity: Double? = 1, cost: Double = 10, price: Double?) -> HoldingRow {
    HoldingRow(holding: StockHolding(id: abs(symbol.hashValue), currency: "USD", symbol: symbol, name: name ?? symbol, assetType: type,
                                     quantity: quantity, averageCost: cost, sector: sector),
               quote: price.map { Quote(symbol: symbol, price: $0) })
}

struct SizeAllocationTests {
    @Test func companiesAreSizedByMarketValueInTheirOwnMarket() {
        #expect(SizeGroup.company(10e9, market: .us) == .large && SizeGroup.company(9.9e9, market: .us) == .mid)
        #expect(SizeGroup.company(1.9e9, market: .us) == .small)
        #expect(SizeGroup.company(1.06e12, market: .india) == .large && SizeGroup.company(3e11, market: .india) == .small)
    }

    @Test func etfsAreSizedByTheirTypesOnly() {
        #expect(SizeGroup.etf(types: ["S&P 500"]) == .large && SizeGroup.etf(types: ["Mid Cap Growth"]) == .mid)
        #expect(SizeGroup.etf(types: ["Gold"]) == SizeGroup.none && SizeGroup.etf(types: ["Long Treasury"]) == SizeGroup.none)
        #expect(SizeGroup.etf(types: ["Large Cap", "Mid Cap"]) == nil && SizeGroup.etf(types: ["Robotics"]) == nil)
    }

    @Test func splitsBySizeAndUsesAPickOnlyWhenTheSizeIsUnknown() {
        let rows = [row("BIG", price: 50), row("TINY", price: 10), row("MDY", type: "ETF", price: 20), row("THEME", type: "ETF", price: 20),
                    row("NONE", quantity: nil, price: 5)]
        // An ETF's market value is the size of the fund, so it does not count.
        let facts = ["BIG": HoldingFacts(marketCap: 3e12), "TINY": HoldingFacts(marketCap: 1e9), "THEME": HoldingFacts(marketCap: 1e8)]
        func split(_ picks: [String: SizeGroup]) -> SizeAllocation {
            SizeAllocation(market: .us, rows: rows, basis: .currentValue, facts: facts, etfTypes: ["MDY": ["Mid Cap"]], picks: picks)
        }
        let before = split([:])
        #expect(before.slices.map(\.name) == ["Large cap", "Mid cap", "Small cap", "Size not set"])
        #expect(before.slices.map(\.share) == [50, 20, 10, 20] && before.unknownShare == 20 && before.leftOut == ["NONE"])
        #expect(before.slices[3].holdings[0].needsPick && !before.slices[0].holdings[0].needsPick)
        #expect(split(["THEME": .small, "BIG": .small]).slices.map(\.share) == [50, 20, 30])
    }
}

struct HoldingInsightsTests {
    @Test func themesPreferTheNarrowTechnologyTheme() {
        func theme(_ sector: String, _ types: [String] = [], _ name: String = "") -> String {
            HoldingTheme.name(sector: sector, types: types, holding: name)
        }
        #expect(theme("Technology") == "Software and internet")
        #expect(theme("Technology", [], "Alpha Semiconductor") == "Chips and memory")
        #expect(theme("No sector", ["Gold"]) == "Metals and commodities" && theme("Nothing known") == "Other")
        // "AI" is a word of its own, not a part of one.
        #expect(theme("Retail chain") == "Consumer")
    }

    @Test func technologyThemesAddUp() {
        let holdings = ValuedHolding.list([row("A", sector: "Semiconductors", price: 30), row("B", sector: "Software", price: 30),
                                           row("C", sector: "Banks", price: 40)], etfTypes: [:])
        #expect(HoldingTheme.technologyShare(HoldingTheme.groups(holdings)) == 60)
    }

    @Test func betaIsWeightedAndLeavesOutUnreliableOnes() {
        let holdings = ValuedHolding.list([row("A", price: 60), row("B", price: 20), row("C", price: 20)], etfTypes: [:])
        let risk = MarketRisk(holdings, facts: ["A": HoldingFacts(beta: 1), "B": HoldingFacts(beta: 2), "C": HoldingFacts(beta: 9)])
        #expect(risk.beta == 1.25 && risk.covered == 80 && risk.leftOut == ["C"])
        #expect(MarketRisk(holdings, facts: [:]).beta == nil)
    }

    @Test func theRangeIsClampedAndNeedsBothEnds() {
        let facts = HoldingFacts(week52High: 200, week52Low: 100)
        #expect(facts.rangePercent(price: 150) == 50 && facts.rangePercent(price: 250) == 100 && facts.rangePercent(price: nil) == nil)
        #expect(HoldingFacts(week52High: 200).rangePercent(price: 150) == nil)
    }

    @Test func holdingsAndSectorsAboveTheLimitsAreListedWithTheMoneyAbove() {
        let holdings = ValuedHolding.list([row("A", sector: "Tech", price: 60), row("B", sector: "Tech", price: 5), row("C", price: 35)],
                                          etfTypes: [:])
        let over = LimitExcess.list(holdings, plan: PortfolioPlan(maxHolding: 40, maxSector: 50))
        #expect(over.map(\.name) == ["A", "Tech"] && over.map { $0.amount.rounded() } == [20, 15])
    }

    @Test func targetsSayWhatToAddOrTrim() {
        let split = SizeAllocation(market: .us, rows: [row("A", price: 80), row("B", price: 20)], basis: .currentValue,
                                   facts: ["A": HoldingFacts(marketCap: 1e12), "B": HoldingFacts(marketCap: 1e9)], etfTypes: [:], picks: [:])
        let rows = TargetRow.list(split, plan: PortfolioPlan(targets: [.large: 60, .small: 20.5]))
        #expect(rows.map(\.gap) == [-20, nil, nil] && rows.map(\.target) == [60, nil, 20.5])
    }

    @Test func theMapFillsItsAreaWithoutOverlap() {
        let holdings = ValuedHolding.list([60, 25, 10, 5].enumerated().map { row("S\($0)", price: $1) }, etfTypes: [:])
        let tiles = MapTile.layOut(holdings, aspect: 1.5)
        #expect(tiles.count == 4 && abs(tiles.reduce(0) { $0 + $1.width * $1.height } - 1) < 0.0001)
        for (index, tile) in tiles.enumerated() {
            #expect(abs(tile.width * tile.height * 100 - tile.holding.share) < 0.0001)
            #expect(tile.left >= 0 && tile.top >= 0 && tile.left + tile.width < 1.0001 && tile.top + tile.height < 1.0001)
            for other in tiles[(index + 1)...] {
                let apart = tile.left + tile.width <= other.left + 0.0001 || other.left + other.width <= tile.left + 0.0001
                    || tile.top + tile.height <= other.top + 0.0001 || other.top + other.height <= tile.top + 0.0001
                #expect(apart)
            }
        }
        #expect(MapTile.layOut([], aspect: 2).isEmpty)
    }
}

@MainActor
struct HoldingInsightsModelTests {
    private func model(_ store: any PortfolioPlanStoring = InMemoryPortfolioPlanStore()) -> HoldingInsightsModel {
        HoldingInsightsModel(market: .us, marketData: DemoMarketDataService(), etfs: DemoEtfCatalogService(), store: store, repollDelay: .zero)
    }

    @Test func loadsCompanyFiguresAndEtfTypes() async {
        let model = model()
        await model.load([StockHolding(id: 1, currency: "USD", symbol: "AAA", name: "A", quantity: 1, averageCost: 1),
                          StockHolding(id: 2, currency: "USD", symbol: "GGG", name: "G", assetType: "ETF", quantity: 1, averageCost: 1)])
        #expect(model.facts["AAA"]?.week52High == 160 && model.etfTypes["GGG"] == ["Gold"] && !model.isLoading && model.error == nil)
    }

    @Test func thePlanIsCheckedAndKept() {
        let store = InMemoryPortfolioPlanStore()
        let model = model(store)
        func save(_ large: String, _ holding: String) -> String? {
            model.savePlan(targets: [.large: large, .mid: "40", .small: ""], maxHolding: holding, maxSector: "", decimalSeparator: ".")
        }
        #expect(save("sixty", "10") != nil && save("70", "10") != nil && save("60", "0") != nil && save("60", "101") != nil)
        #expect(store.load(market: .us) == nil)
        #expect(save("60", "12.5") == nil)
        model.pick(.small, for: "THEME")
        #expect(self.model(store).plan == PortfolioPlan(targets: [.large: 60, .mid: 40], maxHolding: 12.5, picks: ["THEME": .small]))
        model.pick(nil, for: "THEME")
        #expect(store.load(market: .us)?.picks.isEmpty == true && store.load(market: .india) == nil)
    }
}

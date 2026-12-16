import Testing
@testable import FolioKit

struct SectorAllocationTests {
    private func row(_ symbol: String, sector: String?, quantity: Double?, cost: Double, price: Double?) -> HoldingRow {
        HoldingRow(holding: StockHolding(id: symbol.hashValue, currency: "USD", symbol: symbol, name: symbol, quantity: quantity,
                                         averageCost: cost, sector: sector),
                   quote: price.map { Quote(symbol: symbol, price: $0) })
    }

    @Test func groupsBySectorLargestFirstWithSharesOfTheTotal() {
        let rows = [
            row("A", sector: "Tech", quantity: 10, cost: 10, price: 30),   // 300
            row("B", sector: "Tech", quantity: 10, cost: 10, price: 10),   // 100
            row("C", sector: "Banks", quantity: 10, cost: 10, price: 60),  // 600
        ]
        let result = SectorAllocation(rows: rows, basis: .currentValue)
        #expect(result.total == 1_000 && result.holdingCount == 3)
        #expect(result.slices.map(\.name) == ["Banks", "Tech"])
        #expect(result.slices.map(\.share) == [60, 40])
        #expect(result.slices[1].holdings.map(\.symbol) == ["A", "B"])
        #expect(result.slices[1].holdings.map(\.share) == [30, 10])
        #expect(result.leftOut.isEmpty)
    }

    @Test func theInvestedBasisIgnoresPrices() {
        let rows = [row("A", sector: "Tech", quantity: 10, cost: 10, price: nil)]
        #expect(SectorAllocation(rows: rows, basis: .invested).total == 100)
        let current = SectorAllocation(rows: rows, basis: .currentValue)
        #expect(current.total == 0 && current.slices.isEmpty && current.leftOut == ["A"])
    }

    @Test func missingOrBlankSectorsGoToNoSectorAndMissingQuantityIsLeftOut() {
        let rows = [
            row("A", sector: nil, quantity: 1, cost: 1, price: 5),
            row("B", sector: "  ", quantity: 1, cost: 1, price: 5),
            row("C", sector: "Tech", quantity: nil, cost: 1, price: 5),
        ]
        let result = SectorAllocation(rows: rows, basis: .currentValue)
        #expect(result.slices.map(\.name) == [SectorAllocation.noSector])
        #expect(result.slices[0].holdings.count == 2 && result.leftOut == ["C"])
    }

    @Test func equalAmountsKeepAStableOrder() {
        let rows = [row("B", sector: "Z", quantity: 1, cost: 1, price: 1), row("A", sector: "Y", quantity: 1, cost: 1, price: 1)]
        #expect(SectorAllocation(rows: rows, basis: .currentValue).slices.map(\.name) == ["Y", "Z"])
    }
}

@MainActor
struct PortfolioOverviewModelTests {
    @Test func loadsBothMarketsAndPicksThemByMarket() async {
        let overview = PortfolioOverviewModel(service: DemoPortfolioService(), marketData: DemoMarketDataService(), repollDelay: .zero)
        await overview.load()
        #expect(overview.us.state == .loaded && overview.india.state == .loaded)
        #expect(overview.model(for: .india).currency == "INR" && overview.model(for: .us).currency == "USD")
        #expect(overview.markets.count == 2)
    }
}

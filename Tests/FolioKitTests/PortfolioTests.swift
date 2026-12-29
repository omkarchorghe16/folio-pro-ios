import Foundation
import Testing
@testable import FolioKit

struct PortfolioServiceTests {
    private let base = URL(string: "http://mac.local:8090")!

    @Test func decodesTheSummaryFromTheMarketsPath() async throws {
        let transport = StubTransport([.init(body: try Fixture.data("portfolio-summary"))])
        let summary = try await PortfolioService(client: APIClient(baseURL: base, transport: transport)).summary(market: .india)

        #expect(summary.totals?.currentValue == 12_500)
        #expect(summary.assets.map(\.name) == ["Stocks", "Gold"])
        #expect(summary.assets[1].subAssets.first?.name == "Coins")
        #expect(summary.history.count == 2)
        #expect(!summary.isEmpty)
        #expect(transport.requests.first?.url?.path == "/api/v1/users/1/portfolio-entries/India/summary")
    }

    @Test func aMonthlessSummaryIsEmpty() async throws {
        let transport = StubTransport([.init(body: try Fixture.data("portfolio-summary-empty"))])
        let summary = try await PortfolioService(client: APIClient(baseURL: base, transport: transport)).summary(market: .us)
        #expect(summary.isEmpty && summary.totals == nil && summary.latestMonth == nil)
        #expect(transport.requests.first?.url?.path == "/api/v1/users/1/portfolio-entries/US/summary")
    }

    @Test func decodesHoldingsWithAndWithoutAQuantity() async throws {
        let transport = StubTransport([.init(body: try Fixture.data("stock-holdings-india"))])
        let holdings = try await PortfolioService(client: APIClient(baseURL: base, transport: transport)).holdings(market: .india)
        #expect(holdings.map(\.symbol) == ["AAA", "BBB"])
        #expect(holdings[0].quantity == 10 && holdings[1].quantity == nil)
        #expect(holdings[1].assetType == "ETF" && holdings[1].sector == nil)
        #expect(transport.requests.first?.url?.path == "/api/v1/users/1/stock-holdings/India")
    }
}

struct HoldingCalculationTests {
    private let holding = StockHolding(id: 1, currency: "USD", symbol: "A", name: "A", quantity: 10, averageCost: 80)

    @Test func valueAndProfitNeedAPriceAndAQuantity() {
        let row = HoldingRow(holding: holding, quote: Quote(symbol: "A", price: 100, changePercent: 1.5))
        #expect(row.invested == 800 && row.currentValue == 1000 && row.profit == 200)
        #expect(row.profitPercent == 25 && row.dayChangePercent == 1.5)
    }

    @Test func withoutAPriceNothingIsValued() {
        let row = HoldingRow(holding: holding, quote: nil)
        #expect(row.invested == 800 && row.currentValue == nil && row.profit == nil && row.profitPercent == nil)
    }

    @Test func withoutAQuantityOnlyThePercentIsKnown() {
        let unknown = StockHolding(id: 2, currency: "USD", symbol: "B", name: "B", quantity: nil, averageCost: 50)
        let row = HoldingRow(holding: unknown, quote: Quote(symbol: "B", price: 60))
        #expect(row.invested == nil && row.currentValue == nil && row.profit == nil)
        #expect(row.profitPercent == 20)
    }

    @Test func aZeroCostGivesNoPercent() {
        let free = StockHolding(id: 3, currency: "USD", symbol: "C", name: "C", quantity: 1, averageCost: 0)
        #expect(HoldingRow(holding: free, quote: Quote(symbol: "C", price: 5)).profitPercent == nil)
    }

    @Test func totalsCountOnlyValuedHoldings() {
        let rows = [
            HoldingRow(holding: holding, quote: Quote(symbol: "A", price: 100)),
            HoldingRow(holding: StockHolding(id: 2, currency: "USD", symbol: "B", name: "B", quantity: nil, averageCost: 50), quote: Quote(symbol: "B", price: 60)),
            HoldingRow(holding: StockHolding(id: 3, currency: "USD", symbol: "C", name: "C", quantity: 5, averageCost: 10), quote: nil),
        ]
        let totals = HoldingTotals(rows: rows)
        #expect(totals?.invested == 800 && totals?.currentValue == 1000 && totals?.profit == 200)
        #expect(totals?.valuedCount == 1 && totals?.count == 3)
        #expect(HoldingTotals(rows: [rows[2]]) == nil)
    }
}

private final class FakePortfolioService: PortfolioServicing, @unchecked Sendable {
    var summaryResult: Result<PortfolioSummary, APIError> = .success(PortfolioSummary(currency: "USD"))
    var holdingsResult: Result<[StockHolding], APIError> = .success([])
    func summary(market: WatchlistMarket) async throws -> PortfolioSummary { try summaryResult.get() }
    func holdings(market: WatchlistMarket) async throws -> [StockHolding] { try holdingsResult.get() }
    func manualAssetTypes(market: WatchlistMarket) async throws -> [String] { [] }
    func setManual(market: WatchlistMarket, assetType: String, manual: Bool) async throws -> [String] { [] }
    func month(market: WatchlistMarket, month: String) async throws -> PortfolioMonth { throw APIError.network("unused") }
    func saveMonth(market: WatchlistMarket, month: String, request: PortfolioMonthRequest) async throws {}
    func createHolding(market: WatchlistMarket, holding: NewHolding) async throws {}
    func updateHolding(market: WatchlistMarket, id: Int, position: HoldingPosition) async throws {}
    func deleteHolding(market: WatchlistMarket, id: Int) async throws {}
}

@MainActor
struct PortfolioViewModelTests {
    @Test func loadsAndOrdersHoldingsByValue() async {
        let model = PortfolioViewModel(service: DemoPortfolioService(), marketData: DemoMarketDataService(), repollDelay: .zero)
        await model.load()
        await model.waitForPrices()

        #expect(model.state == .loaded)
        #expect(model.summary?.totals?.profit == 2_500)
        // Demo prices are 100 and 125.5; only AAA (quantity 10) has a value, BBB has no quantity.
        #expect(model.rows.map(\.holding.symbol) == ["AAA", "CCC", "DDD", "BBB"])
        #expect(model.holdingTotals?.currentValue == 2_108)
        #expect(!model.isUpdatingPrices)
    }

    @Test func anEmptyMarketIsEmpty() async {
        let model = PortfolioViewModel(service: FakePortfolioService(), repollDelay: .zero)
        await model.load()
        #expect(model.isEmpty)
    }

    @Test func aFailureIsReportedAndRetrySucceeds() async {
        let service = FakePortfolioService()
        service.holdingsResult = .failure(.network("offline"))
        let model = PortfolioViewModel(service: service, repollDelay: .zero)
        await model.load()
        guard case .failed = model.state else { Issue.record("expected failure"); return }
        service.holdingsResult = .success([])
        await model.load()
        #expect(model.state == .loaded)
    }

    @Test func switchingMarketReloadsAndKeepsCurrencyRight() async {
        let model = PortfolioViewModel(service: DemoPortfolioService(), repollDelay: .zero)
        await model.load()
        await model.select(market: .india)
        await model.waitForPrices()
        #expect(model.market == .india && model.currency == "INR")
        #expect(model.holdings.allSatisfy { $0.currency == "INR" })
    }
}

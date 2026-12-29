import Foundation

public protocol PortfolioServicing: Sendable {
    func summary(market: WatchlistMarket) async throws -> PortfolioSummary
    func holdings(market: WatchlistMarket) async throws -> [StockHolding]
    /// Codes of the asset types that show the typed amount instead of the holdings' value.
    func manualAssetTypes(market: WatchlistMarket) async throws -> [String]
    func setManual(market: WatchlistMarket, assetType: String, manual: Bool) async throws -> [String]
    func month(market: WatchlistMarket, month: String) async throws -> PortfolioMonth
    func saveMonth(market: WatchlistMarket, month: String, request: PortfolioMonthRequest) async throws
    func createHolding(market: WatchlistMarket, holding: NewHolding) async throws
    func updateHolding(market: WatchlistMarket, id: Int, position: HoldingPosition) async throws
    func deleteHolding(market: WatchlistMarket, id: Int) async throws
}

/// Portfolio totals, monthly entries and stock holdings from folio-portfolio-api.
public struct PortfolioService: PortfolioServicing {
    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    public func summary(market: WatchlistMarket) async throws -> PortfolioSummary {
        try await client.get(PortfolioSummary.self, path: path("portfolio-entries", market) + "/summary")
    }

    public func holdings(market: WatchlistMarket) async throws -> [StockHolding] {
        try await client.get([StockHolding].self, path: path("stock-holdings", market))
    }

    public func manualAssetTypes(market: WatchlistMarket) async throws -> [String] {
        try await client.get(ValueSourcesAnswer.self, path: path("portfolio-value-sources", market)).manualAssetTypes
    }

    public func setManual(market: WatchlistMarket, assetType: String, manual: Bool) async throws -> [String] {
        try await client.put(ValueSourcesAnswer.self, path: path("portfolio-value-sources", market) + "/\(assetType)",
                             body: ManualBody(manual: manual)).manualAssetTypes
    }

    public func month(market: WatchlistMarket, month: String) async throws -> PortfolioMonth {
        try await client.get(PortfolioMonth.self, path: path("portfolio-entries", market) + "/months/\(month)")
    }

    public func saveMonth(market: WatchlistMarket, month: String, request: PortfolioMonthRequest) async throws {
        try await client.put(path: path("portfolio-entries", market) + "/months/\(month)", body: request)
    }

    public func createHolding(market: WatchlistMarket, holding: NewHolding) async throws {
        try await client.post(path: path("stock-holdings", market), body: holding)
    }

    public func updateHolding(market: WatchlistMarket, id: Int, position: HoldingPosition) async throws {
        try await client.put(path: path("stock-holdings", market) + "/\(id)", body: position)
    }

    public func deleteHolding(market: WatchlistMarket, id: Int) async throws {
        try await client.delete(path: path("stock-holdings", market) + "/\(id)")
    }

    private func path(_ resource: String, _ market: WatchlistMarket) -> String {
        "/api/v1/users/\(userID)/\(resource)/\(market.portfolioPath)"
    }

    private struct ValueSourcesAnswer: Decodable, Sendable { let manualAssetTypes: [String] }
    private struct ManualBody: Encodable, Sendable { let manual: Bool }
}

/// Made-up figures for previews, demos and UI tests.
public struct DemoPortfolioService: PortfolioServicing {
    public init() {}

    public func summary(market: WatchlistMarket) async throws -> PortfolioSummary {
        let currency = market == .us ? "USD" : "INR"
        return PortfolioSummary(
            currency: currency, latestMonth: "2026-11",
            totals: PortfolioTotals(investedAmount: 10_000, currentValue: 12_500, profit: 2_500, profitPercent: 25),
            assets: [
                PortfolioAsset(assetType: "STOCKS", name: "Stocks", investedAmount: 7_000, currentValue: 9_500, profit: 2_500,
                               profitPercent: 35.7, allocationPercent: 76),
                PortfolioAsset(assetType: "GOLD", name: "Gold", investedAmount: 3_000, currentValue: 3_000, profit: 0,
                               profitPercent: 0, allocationPercent: 24),
            ],
            history: [PortfolioHistoryPoint(month: "2026-10", investedAmount: 9_000, currentValue: 11_000, profit: 2_000),
                      PortfolioHistoryPoint(month: "2026-11", investedAmount: 10_000, currentValue: 12_500, profit: 2_500)])
    }

    public func holdings(market: WatchlistMarket) async throws -> [StockHolding] {
        let currency = market == .us ? "USD" : "INR"
        return [
            StockHolding(id: 1, currency: currency, symbol: "AAA", name: "Alpha Corp", quantity: 10, averageCost: 80, sector: "Banks"),
            StockHolding(id: 2, currency: currency, symbol: "BBB", name: "Beta Inc", quantity: nil, averageCost: 50),
            StockHolding(id: 3, currency: currency, symbol: "CCC", name: "Gamma Ltd", quantity: 5, averageCost: 160, sector: "Technology"),
            StockHolding(id: 4, currency: currency, symbol: "DDD", name: "Delta Fund", assetType: "ETF", quantity: 2, averageCost: 150),
        ]
    }

    public func manualAssetTypes(market: WatchlistMarket) async throws -> [String] { [] }

    public func setManual(market: WatchlistMarket, assetType: String, manual: Bool) async throws -> [String] {
        manual ? [assetType] : []
    }

    public func month(market: WatchlistMarket, month: String) async throws -> PortfolioMonth {
        PortfolioMonth(
            month: month, saved: true,
            entries: [PortfolioEntry(assetType: "STOCKS", investedAmount: 7_000, currentValue: 9_500),
                      PortfolioEntry(assetType: "GOLD", investedAmount: 3_000, currentValue: 3_000)],
            assetTypes: [PortfolioAssetType(assetType: "STOCKS", name: "Stocks"),
                         PortfolioAssetType(assetType: "GOLD", name: "Gold")])
    }

    // Demo data is fixed: saving succeeds and changes nothing.
    public func saveMonth(market: WatchlistMarket, month: String, request: PortfolioMonthRequest) async throws {}
    public func createHolding(market: WatchlistMarket, holding: NewHolding) async throws {}
    public func updateHolding(market: WatchlistMarket, id: Int, position: HoldingPosition) async throws {}
    public func deleteHolding(market: WatchlistMarket, id: Int) async throws {}
}

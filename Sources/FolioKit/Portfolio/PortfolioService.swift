import Foundation

public protocol PortfolioServicing: Sendable {
    func summary(market: WatchlistMarket) async throws -> PortfolioSummary
    func holdings(market: WatchlistMarket) async throws -> [StockHolding]
}

/// Portfolio totals and stock holdings from folio-portfolio-api. Read only for now.
public struct PortfolioService: PortfolioServicing {
    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int = 1) {
        self.client = client
        self.userID = userID
    }

    public func summary(market: WatchlistMarket) async throws -> PortfolioSummary {
        try await client.get(PortfolioSummary.self, path: "/api/v1/users/\(userID)/portfolio-entries/\(market.portfolioPath)/summary")
    }

    public func holdings(market: WatchlistMarket) async throws -> [StockHolding] {
        try await client.get([StockHolding].self, path: "/api/v1/users/\(userID)/stock-holdings/\(market.portfolioPath)")
    }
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
        ]
    }
}

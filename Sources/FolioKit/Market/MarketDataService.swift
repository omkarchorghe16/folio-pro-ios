import Foundation

public protocol MarketDataServicing: Sendable {
    /// `details` also asks for the ratios and profile of each row (`Quote.extras`), which the watchlist columns need.
    func quotes(market: WatchlistMarket, symbols: [String], details: Bool) async throws -> QuoteBatch
}

extension MarketDataServicing {
    public func quotes(market: WatchlistMarket, symbols: [String]) async throws -> QuoteBatch {
        try await quotes(market: market, symbols: symbols, details: false)
    }
}

/// Prices from folio-market-feed-svc: `POST /api/market/us` and `/api/market/india` with `{symbols, details}`.
/// The call reads data (it may ask a provider to refresh) and changes nothing of the user's.
public struct MarketDataService: MarketDataServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func quotes(market: WatchlistMarket, symbols: [String], details: Bool) async throws -> QuoteBatch {
        guard !symbols.isEmpty else { return QuoteBatch(quotes: [], refreshing: []) }
        let path = market == .us ? "/api/market/us" : "/api/market/india"
        let answer = try await client.post(Answer.self, path: path, body: Request(symbols: symbols, details: details))
        return QuoteBatch(quotes: answer.rows, refreshing: answer.refreshing ?? [])
    }

    private struct Request: Encodable, Sendable { let symbols: [String]; let details: Bool }
    private struct Answer: Decodable, Sendable { let rows: [Quote]; let refreshing: [String]? }
}

public struct DemoMarketDataService: MarketDataServicing {
    public init() {}

    public func quotes(market: WatchlistMarket, symbols: [String], details: Bool) async throws -> QuoteBatch {
        let quotes = symbols.enumerated().map { index, symbol in
            Quote(symbol: symbol, price: 100 + Double(index) * 25.5, change: index.isMultiple(of: 2) ? 1.25 : -0.8,
                  changePercent: index.isMultiple(of: 2) ? 1.2 : -0.8, companyName: symbol,
                  extras: details ? ["peRatio": .number(21.5), "marketCap": .number(index == 0 ? 2_500_000_000 : 1_500_000_000),
                                     "sector": .text("Technology"), "beta": .number(index == 0 ? 0.9 : 1.6),
                                     "week52Low": .number(80), "week52High": .number(160)] : [:])
        }
        return QuoteBatch(quotes: quotes, refreshing: [])
    }
}

import Foundation

public protocol MarketDataServicing: Sendable {
    func quotes(market: WatchlistMarket, symbols: [String]) async throws -> QuoteBatch
}

/// Prices from folio-market-feed-svc: `POST /api/market/us` and `/api/market/india` with `{symbols, details}`.
/// The call reads data (it may ask a provider to refresh) and changes nothing of the user's.
public struct MarketDataService: MarketDataServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func quotes(market: WatchlistMarket, symbols: [String]) async throws -> QuoteBatch {
        guard !symbols.isEmpty else { return QuoteBatch(quotes: [], refreshing: []) }
        let path = market == .us ? "/api/market/us" : "/api/market/india"
        let answer = try await client.post(Answer.self, path: path, body: Request(symbols: symbols, details: false))
        return QuoteBatch(quotes: answer.rows, refreshing: answer.refreshing ?? [])
    }

    private struct Request: Encodable, Sendable { let symbols: [String]; let details: Bool }
    private struct Answer: Decodable, Sendable { let rows: [Quote]; let refreshing: [String]? }
}

public struct DemoMarketDataService: MarketDataServicing {
    public init() {}

    public func quotes(market: WatchlistMarket, symbols: [String]) async throws -> QuoteBatch {
        let quotes = symbols.enumerated().map { index, symbol in
            Quote(symbol: symbol, price: 100 + Double(index) * 25.5, change: index.isMultiple(of: 2) ? 1.25 : -0.8,
                  changePercent: index.isMultiple(of: 2) ? 1.2 : -0.8, companyName: symbol)
        }
        return QuoteBatch(quotes: quotes, refreshing: [])
    }
}

import Foundation

/// Asks for prices and, while the backend reports symbols as refreshing, asks again a few times.
public enum QuotePolling {
    /// Calls `onBatch` after every answer. Throws what the service throws; stops quietly when cancelled.
    public static func poll(
        service: any MarketDataServicing, market: WatchlistMarket, symbols: [String],
        repollDelay: Duration, maxRepolls: Int = 3, details: Bool = false, onBatch: @MainActor (QuoteBatch) -> Void
    ) async throws {
        var attempt = 0
        while true {
            try Task.checkCancellation()
            let batch = try await service.quotes(market: market, symbols: symbols, details: details)
            try Task.checkCancellation()
            await onBatch(batch)
            if batch.refreshing.isEmpty || attempt >= maxRepolls { return }
            attempt += 1
            try await Task.sleep(for: repollDelay)
        }
    }
}

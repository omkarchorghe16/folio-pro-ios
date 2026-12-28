import Foundation

/// Prices are asked for in lists (`POST /api/market/us|india` with the symbols), so an answer kept as a whole is of no use once a
/// stock was added to the list, or for the page of one stock. Each row is therefore kept on its own, and offline an answer is
/// put together from the rows.
enum OfflineQuotes {
    static func isQuoteRead(_ url: URL) -> Bool { ["/api/market/us", "/api/market/india"].contains(url.path) }

    private struct Asked: Decodable { let symbols: [String]; let details: Bool? }

    private static func asked(_ request: URLRequest) -> Asked? {
        guard let url = request.url, isQuoteRead(url), let body = request.httpBody else { return nil }
        return try? JSONDecoder().decode(Asked.self, from: body)
    }

    private static func rowKey(_ url: URL, _ symbol: String, details: Bool) -> String {
        // "INFY.NS" of a watchlist and "INFY" of its stock page are the same stock.
        let market: WatchlistMarket = url.path.hasSuffix("/us") ? .us : .india
        return ResponseCache.hash(Data("ROW \(url.absoluteString) \(WatchlistSymbol.normalized(symbol, market: market)) \(details)".utf8))
    }

    static func store(_ data: Data, for request: URLRequest, in cache: ResponseCache, epoch: Int) {
        guard let asked = asked(request), let url = request.url,
              let answer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = answer["rows"] as? [[String: Any]] else { return }
        for row in rows {
            guard let symbol = row["symbol"] as? String, let data = try? JSONSerialization.data(withJSONObject: row) else { continue }
            cache.store(data, key: rowKey(url, symbol, details: asked.details == true), epoch: epoch)
        }
    }

    /// The rows that are saved, with the date of the oldest; nil when none is. The details of a stock and its newest price can
    /// come from two answers: the newer one wins field by field.
    static func answer(for request: URLRequest, from cache: ResponseCache) -> (data: Data, savedAt: Date)? {
        guard let asked = asked(request), let url = request.url else { return nil }
        var rows: [[String: Any]] = []
        var oldest: Date?
        for symbol in asked.symbols {
            let copies = [true, false].compactMap { cache.load(rowKey(url, symbol, details: $0)) }.sorted { $0.savedAt < $1.savedAt }
            guard let newest = copies.last else { continue }
            var row: [String: Any] = [:]
            for copy in copies {
                guard let fields = try? JSONSerialization.jsonObject(with: copy.data) as? [String: Any] else { continue }
                row.merge(fields) { old, new in new is NSNull ? old : new }
            }
            guard !row.isEmpty else { continue }
            row["symbol"] = symbol
            rows.append(row)
            oldest = min(oldest ?? newest.savedAt, newest.savedAt)
        }
        guard let oldest, let data = try? JSONSerialization.data(withJSONObject: ["rows": rows, "refreshing": [String]()]) else { return nil }
        return (data, oldest)
    }
}

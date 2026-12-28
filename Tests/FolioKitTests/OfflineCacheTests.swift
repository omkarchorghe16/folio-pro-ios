import Foundation
import Testing
@testable import FolioKit

/// Answers until `goOffline()`.
private final class Switchable: HTTPTransport, @unchecked Sendable {
    var offline = false
    /// Never answers, like a Mac that is asleep.
    var silent = false
    var status = 200
    var body = "first"
    var timeouts: [TimeInterval] = []

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        timeouts.append(request.timeoutInterval)
        if silent { try await Task.sleep(for: .seconds(30)) }
        if offline { throw URLError(.cannotConnectToHost) }
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

@MainActor
struct OfflineCacheTests {
    private let base = Switchable()
    private let cache = ResponseCache(directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
    private let status = OfflineStatus()

    private var client: APIClient {
        APIClient(baseURL: URL(string: "http://mac.local:8090")!,
                  transport: CachingTransport(base: base, cache: cache, status: status))
    }

    @Test func aReadIsAnsweredFromTheCopyWhileOfflineAndSaysSo() async throws {
        defer { cache.clear() }
        #expect(try await client.getText(path: "/healthz") == "first")
        _ = try await client.getData(path: "/api/v1/watchlists", query: ["market": "US"])
        base.offline = true
        #expect(try await client.getData(path: "/api/v1/watchlists", query: ["market": "US"]) == Data("first".utf8))
        #expect(status.savedAt != nil)
        base.offline = false
        _ = try await client.getData(path: "/api/v1/watchlists", query: ["market": "US"])
        #expect(status.savedAt == nil)
    }

    @Test func aSilentServerIsWaitedForOnceAndThenLeftAlone() async throws {
        defer { cache.clear() }
        let client = APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: CachingTransport(
            base: base, cache: cache, status: status, waits: (read: 0.05, quotes: 0.05)))
        _ = try await client.getData(path: "/api/a")
        _ = try await client.getData(path: "/api/b")
        base.silent = true
        #expect(try await client.getData(path: "/api/a") == Data("first".utf8), "the copy, after the short wait")
        #expect(base.timeouts.count == 3)
        #expect(try await client.getData(path: "/api/b") == Data("first".utf8))
        #expect(base.timeouts.count == 3, "the server was just found to be away, so it is not asked again")
        await #expect(throws: APIError.self, "nothing saved: a short wait, then the reason") { _ = try await client.getData(path: "/api/c") }
    }

    @Test func aServiceThatIsOffBehindTheAddressCountsAsAway() async throws {
        defer { cache.clear() }
        _ = try await client.getData(path: "/api/a")
        base.status = 502
        #expect(try await client.getData(path: "/api/a") == Data("first".utf8))
        #expect(status.savedAt != nil)
    }

    @Test func offlinePricesAreFoundStockByStock() async throws {
        defer { cache.clear() }
        let prices = MarketDataService(client: client)
        base.body = #"{"rows":[{"symbol":"AAA","price":{"value":10}},{"symbol":"BBB","price":{"value":20}}],"refreshing":[]}"#
        _ = try await prices.quotes(market: .india, symbols: ["AAA", "BBB"], details: true)
        base.body = #"{"rows":[{"symbol":"AAA","price":{"value":11}}],"refreshing":["AAA"]}"#
        _ = try await prices.quotes(market: .india, symbols: ["AAA"], details: false)
        base.offline = true
        let list = try await prices.quotes(market: .india, symbols: ["BBB", "AAA.NS", "NEW"], details: false)
        #expect(list.quotes.map(\.symbol) == ["BBB", "AAA.NS"] && list.quotes.map(\.price) == [20, 11], "another list, with the newest price")
        #expect(list.refreshing.isEmpty)
        let page = try await StockDataService(client: client).data(market: .india, symbol: "BBB")
        #expect(page.data?.number("price") == 20)
        await #expect(throws: APIError.self) { _ = try await prices.quotes(market: .us, symbols: ["AAA"], details: false) }
    }

    @Test func copiesOfAnOlderVersionMoveOutOfCaches() {
        let old = ResponseCache(directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
        old.store(Data("x".utf8), key: "k")
        cache.adopt(from: old.folder)
        #expect(cache.load("k")?.data == Data("x".utf8) && old.load("k") == nil && cache.sizeInBytes() == 1)
        cache.clear()
    }

    @Test func checksWritesAndErrorAnswersAreNeverReplaced() async throws {
        defer { cache.clear() }
        _ = try await client.getText(path: "/healthz")
        _ = try await client.run(method: "GET", path: "/api/digest/health", query: [:])
        try await client.put(path: "/api/x", body: ["a": "b"])
        _ = try await client.getData(path: "/api/y")
        base.status = 500
        await #expect(throws: APIError.self) { _ = try await client.getData(path: "/api/y") }
        base.offline = true
        await #expect(throws: APIError.self) { _ = try await client.getText(path: "/healthz") }
        await #expect(throws: APIError.self) { _ = try await client.run(method: "GET", path: "/api/digest/health", query: [:]) }
        await #expect(throws: APIError.self) { try await client.put(path: "/api/x", body: ["a": "b"]) }
    }

    @Test func quoteRequestsAreKeptByWhatTheyAsk() async throws {
        defer { cache.clear() }
        base.body = #""quotes""#
        _ = try await client.post(String.self, path: "/api/market/us", body: ["symbols": "A"])
        base.offline = true
        #expect(try await client.post(String.self, path: "/api/market/us", body: ["symbols": "A"]) == "quotes")
        await #expect(throws: APIError.self) { _ = try await client.post(String.self, path: "/api/market/us", body: ["symbols": "B"]) }
    }

    @Test func clearingRemovesTheCopies() async throws {
        _ = try await client.getData(path: "/api/y")
        cache.clear()
        base.offline = true
        await #expect(throws: APIError.self) { _ = try await client.getData(path: "/api/y") }
    }
}

import Foundation
import Testing
@testable import FolioKit

/// Answers until `goOffline()`.
private final class Switchable: HTTPTransport, @unchecked Sendable {
    var offline = false
    var status = 200
    var body = "first"
    var timeouts: [TimeInterval] = []

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        timeouts.append(request.timeoutInterval)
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

    @Test func aReadWithASavedCopyWaitsOnlyAFewSecondsForTheServer() async throws {
        defer { cache.clear() }
        _ = try await client.getData(path: "/api/v1/watchlists", query: ["market": "US"])
        _ = try await client.getData(path: "/api/v1/watchlists", query: ["market": "US"])
        _ = try await client.getData(path: "/api/other")
        #expect(base.timeouts[0] == 30, "no copy yet: the usual wait")
        #expect(base.timeouts[1] == CachingTransport.quickLook, "a copy exists: a short wait, then the copy is shown")
        #expect(base.timeouts[2] == 30)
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

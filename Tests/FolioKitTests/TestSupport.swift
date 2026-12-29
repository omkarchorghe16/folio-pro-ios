import Foundation
import Testing
@testable import FolioKit

/// A transport that answers from a queue and remembers every request, so tests need no network. For calls that run at the
/// same time (`async let`) use `init(byPath:)`: their order is not fixed, so a queue could swap the answers.
final class StubTransport: HTTPTransport, @unchecked Sendable {
    struct Reply {
        var status: Int = 200
        var body: Data = Data()
        var headers: [String: String] = [:]
        var error: (any Error)?
    }

    private let lock = NSLock()
    private var replies: [Reply]
    private let repliesByPath: [String: Reply]
    private var seen: [URLRequest] = []

    init(_ replies: [Reply]) {
        self.replies = replies
        repliesByPath = [:]
    }

    init(byPath replies: [String: Reply]) {
        self.replies = []
        repliesByPath = replies
    }

    convenience init(json: String, status: Int = 200, headers: [String: String] = [:]) {
        self.init([Reply(status: status, body: Data(json.utf8), headers: headers)])
    }

    var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return seen
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let reply: Reply = lock.withLock {
            seen.append(request)
            if let path = request.url?.path, let reply = repliesByPath[path] { return reply }
            return replies.count > 1 ? replies.removeFirst() : (replies.first ?? Reply())
        }
        if let error = reply.error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        return (reply.body, response)
    }
}

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }
}

/// A fake for view model tests: each call can succeed or throw.
final class FakeSectorsService: SectorsServicing, @unchecked Sendable {
    var sectors: [ResearchSector] = []
    var favorites: Set<Int> = []
    var order: [Int] = []
    var listError: (any Error)?
    var favoriteError: (any Error)?
    private let lock = NSLock()
    private(set) var savedFavorites: [(id: Int, isFavorite: Bool)] = []

    func listSectors(market: ResearchMarket) async throws -> [ResearchSector] {
        if let listError { throw listError }
        return sectors
    }

    func industries(market: ResearchMarket, sectorID: Int) async throws -> [ResearchIndustry] { [] }

    func favoriteSectorIDs(market: ResearchMarket) async throws -> Set<Int> { favorites }
    func sectorOrder(market: ResearchMarket) async throws -> [Int] { order }
    var orderError: (any Error)?
    private(set) var savedOrders: [[Int]] = []

    func saveSectorOrder(market: ResearchMarket, ids: [Int]) async throws {
        if let orderError { throw orderError }
        lock.withLock { savedOrders.append(ids) }
    }

    func setFavorite(market: ResearchMarket, sectorID: Int, isFavorite: Bool) async throws {
        if let favoriteError { throw favoriteError }
        lock.withLock { savedFavorites.append((sectorID, isFavorite)) }
    }
}

final class MemorySettingsStore: SettingsStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var value: EnvironmentSettings?

    init(_ value: EnvironmentSettings? = nil) { self.value = value }

    func load() -> EnvironmentSettings? { lock.withLock { value } }
    func save(_ settings: EnvironmentSettings) { lock.withLock { value = settings } }
}

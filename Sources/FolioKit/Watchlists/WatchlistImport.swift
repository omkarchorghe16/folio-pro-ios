import Foundation

/// What a watchlist CSV import did. Imports only add: a column named like an existing list adds its new symbols there, other
/// columns make new lists, and nothing is deleted.
public struct WatchlistImportResult: Decodable, Equatable, Sendable {
    public let watchlistsCreated: Int
    public let watchlistsUpdated: Int
    public let itemsCreated: Int
    public let itemsSkipped: Int
    public let itemsInvalid: Int
    public let watchlistNames: [String]

    public init(
        watchlistsCreated: Int, watchlistsUpdated: Int = 0, itemsCreated: Int, itemsSkipped: Int = 0, itemsInvalid: Int = 0,
        watchlistNames: [String] = []
    ) {
        self.watchlistsCreated = watchlistsCreated
        self.watchlistsUpdated = watchlistsUpdated
        self.itemsCreated = itemsCreated
        self.itemsSkipped = itemsSkipped
        self.itemsInvalid = itemsInvalid
        self.watchlistNames = watchlistNames
    }

    private enum Keys: String, CodingKey {
        case watchlistsCreated, watchlistsUpdated, itemsCreated, itemsSkipped, itemsInvalid, watchlistNames
    }

    /// The counts an older service leaves out count as zero.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        watchlistsCreated = try c.decode(Int.self, forKey: .watchlistsCreated)
        watchlistsUpdated = try c.decodeIfPresent(Int.self, forKey: .watchlistsUpdated) ?? 0
        itemsCreated = try c.decode(Int.self, forKey: .itemsCreated)
        itemsSkipped = try c.decodeIfPresent(Int.self, forKey: .itemsSkipped) ?? 0
        itemsInvalid = try c.decodeIfPresent(Int.self, forKey: .itemsInvalid) ?? 0
        watchlistNames = try c.decodeIfPresent([String].self, forKey: .watchlistNames) ?? []
    }

    /// One sentence for the result popup.
    public var summary: String {
        var parts = ["\(itemsCreated) \(itemsCreated == 1 ? "stock" : "stocks") added"]
        if watchlistsCreated > 0 { parts.append("\(watchlistsCreated) new \(watchlistsCreated == 1 ? "list" : "lists")") }
        if watchlistsUpdated > 0 { parts.append("\(watchlistsUpdated) \(watchlistsUpdated == 1 ? "list" : "lists") updated") }
        if itemsSkipped > 0 { parts.append("\(itemsSkipped) already there") }
        if itemsInvalid > 0 { parts.append("\(itemsInvalid) not a valid symbol") }
        return parts.joined(separator: ", ") + "."
    }
}

/// What an ETF types CSV import did (admin only).
public struct EtfImportResult: Decodable, Equatable, Sendable {
    public let categoriesAdded: Int
    public let etfsAdded: Int
    public let membershipsAdded: Int
    public let rowsSkipped: Int

    public init(categoriesAdded: Int, etfsAdded: Int, membershipsAdded: Int, rowsSkipped: Int = 0) {
        self.categoriesAdded = categoriesAdded
        self.etfsAdded = etfsAdded
        self.membershipsAdded = membershipsAdded
        self.rowsSkipped = rowsSkipped
    }

    public var summary: String {
        var text = "\(categoriesAdded) \(categoriesAdded == 1 ? "type" : "types") and \(etfsAdded) \(etfsAdded == 1 ? "ETF" : "ETFs") added"
        if rowsSkipped > 0 { text += ", \(rowsSkipped) rows skipped" }
        return text + "."
    }
}

/// CSV imports. The file is read on the phone and sent as it is; the service checks it.
public protocol ImportServicing: Sendable {
    func importWatchlists(market: WatchlistMarket, fileName: String, contents: Data) async throws -> WatchlistImportResult
    func importEtfTypes(market: WatchlistMarket, fileName: String, contents: Data) async throws -> EtfImportResult
}

public struct ImportService: ImportServicing {
    /// The largest file the phone sends; the services refuse more than a few hundred kilobytes anyway.
    public static let maximumBytes = 2_000_000

    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int) {
        self.client = client
        self.userID = userID
    }

    public func importWatchlists(market: WatchlistMarket, fileName: String, contents: Data) async throws -> WatchlistImportResult {
        try await client.upload(
            WatchlistImportResult.self, path: "/api/v1/watchlists/import",
            query: ["market": market == .us ? "USA" : "India", "userId": String(userID)], fileName: fileName, contents: contents)
    }

    public func importEtfTypes(market: WatchlistMarket, fileName: String, contents: Data) async throws -> EtfImportResult {
        try await client.upload(
            EtfImportResult.self, path: "/api/v1/etf-catalog/\(market == .us ? "us" : "india")/import",
            fileName: fileName, contents: contents)
    }
}

public struct DemoImportService: ImportServicing {
    public init() {}

    public func importWatchlists(market: WatchlistMarket, fileName: String, contents: Data) async throws -> WatchlistImportResult {
        WatchlistImportResult(watchlistsCreated: 1, itemsCreated: 3, watchlistNames: ["Imported"])
    }

    public func importEtfTypes(market: WatchlistMarket, fileName: String, contents: Data) async throws -> EtfImportResult {
        EtfImportResult(categoriesAdded: 1, etfsAdded: 2, membershipsAdded: 2)
    }
}

/// The columns the person picked for the watchlist table, in order (`/api/v1/users/{id}/watchlist-column-preferences`).
/// The web app reads the same record, so a choice made on one shows on the other.
public protocol ColumnPreferencesServicing: Sendable {
    /// The saved keys in order; the defaults when none were ever saved.
    func columns() async throws -> [String]
    func save(_ keys: [String]) async throws -> [String]
}

public struct ColumnPreferencesService: ColumnPreferencesServicing {
    private let client: APIClient
    private let userID: Int

    public init(client: APIClient, userID: Int) {
        self.client = client
        self.userID = userID
    }

    private struct Column: Codable, Sendable { let columnKey: String; let displayOrder: Int }
    private struct Answer: Decodable, Sendable { let columns: [Column] }
    private struct Request: Encodable, Sendable { let columns: [Column] }

    private var path: String { "/api/v1/users/\(userID)/watchlist-column-preferences" }

    public func columns() async throws -> [String] {
        do {
            let answer = try await client.getFresh(Answer.self, path: path)
            return Self.keys(answer.columns)
        } catch let error as APIError where error.status == 404 {
            return WatchlistColumn.defaultKeys
        }
    }

    public func save(_ keys: [String]) async throws -> [String] {
        let request = Request(columns: keys.enumerated().map { Column(columnKey: $1, displayOrder: $0 + 1) })
        return Self.keys(try await client.put(Answer.self, path: path, body: request).columns)
    }

    private static func keys(_ columns: [Column]) -> [String] {
        let keys = WatchlistColumn.current(columns.sorted { $0.displayOrder < $1.displayOrder }.map(\.columnKey))
        return keys.isEmpty ? WatchlistColumn.defaultKeys : keys
    }
}

public final class DemoColumnPreferencesService: ColumnPreferencesServicing, @unchecked Sendable {
    private let lock = NSLock()
    private var keys = WatchlistColumn.defaultKeys + [WeekRange.columnKey]

    public init() {}

    public func columns() async throws -> [String] { lock.withLock { keys } }

    public func save(_ keys: [String]) async throws -> [String] {
        lock.withLock { self.keys = keys }
        return keys
    }
}

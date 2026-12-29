import Foundation

/// What the Home Screen widget shows. The app writes it after each portfolio load; the widget only reads it, so the widget
/// needs no server, no sign in and no token.
public struct PortfolioSnapshot: Codable, Equatable, Sendable {
    public struct Market: Codable, Equatable, Identifiable, Sendable {
        public let market: WatchlistMarket
        public let currency: String
        /// Amounts are nil while they are hidden: they are not even written to the file.
        public var value: Double?
        public var dayChange: Double?
        public let dayChangePercent: Double?
        /// When these figures came from the server.
        public let asOf: Date
        public var id: String { market.rawValue }

        public init(market: WatchlistMarket, currency: String, value: Double?, dayChange: Double?, dayChangePercent: Double?, asOf: Date) {
            self.market = market
            self.currency = currency
            self.value = value
            self.dayChange = dayChange
            self.dayChangePercent = dayChangePercent
            self.asOf = asOf
        }

        var withoutAmounts: Market {
            var copy = self
            copy.value = nil
            copy.dayChange = nil
            return copy
        }
    }

    public var markets: [Market]
    public var amountsHidden: Bool

    public init(markets: [Market] = [], amountsHidden: Bool = true) {
        self.markets = markets
        self.amountsHidden = amountsHidden
    }

    /// The oldest of the shown figures, so the widget never looks newer than it is.
    public var asOf: Date? { markets.map(\.asOf).min() }

    /// Made-up figures for the widget gallery.
    public static func sample(at date: Date) -> PortfolioSnapshot {
        PortfolioSnapshot(markets: [
            Market(market: .us, currency: "USD", value: 12_500, dayChange: 85.4, dayChangePercent: 0.69, asOf: date),
            Market(market: .india, currency: "INR", value: 250_000, dayChange: -1_120, dayChangePercent: -0.45, asOf: date),
        ], amountsHidden: false)
    }
}

public protocol PortfolioSnapshotStoring: Sendable {
    func load() -> PortfolioSnapshot?
    /// Nil removes it.
    func save(_ snapshot: PortfolioSnapshot?)
}

/// A file in the folder that the app and its widget share (an app group). Without that folder (a build without signing) nothing is kept.
public struct FilePortfolioSnapshotStore: PortfolioSnapshotStoring {
    public static let appGroup = "group.io.github.omkarchorghe16.foliopro"
    private let folder: URL?

    public init() { folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup) }
    init(folder: URL) { self.folder = folder }

    private var file: URL? { folder?.appendingPathComponent("portfolio-widget.json") }

    public func load() -> PortfolioSnapshot? {
        file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(PortfolioSnapshot.self, from: $0) }
    }

    public func save(_ snapshot: PortfolioSnapshot?) {
        guard var file else { return }
        guard let snapshot, let data = try? JSONEncoder().encode(snapshot) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        // Readable after the first unlock, since a widget is also drawn while the phone is locked (iOS masks the amounts then).
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? file.setResourceValues(values)
    }
}

public final class InMemoryPortfolioSnapshotStore: PortfolioSnapshotStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var snapshot: PortfolioSnapshot?
    public init(_ snapshot: PortfolioSnapshot? = nil) { self.snapshot = snapshot }
    public func load() -> PortfolioSnapshot? { lock.withLock { snapshot } }
    public func save(_ snapshot: PortfolioSnapshot?) { lock.withLock { self.snapshot = snapshot } }
}

import Foundation

/// Filters saved under a name, to choose again later.
public struct ScreenerPreset: Codable, Equatable, Identifiable, Sendable {
    public let name: String
    public let filters: ScreenerFilters
    public var id: String { name.lowercased() }

    public static let nameLimit = 40
}

/// Keeps the last filters of the stock screener and the named ones on the phone, so that they are there at the next start.
public protocol ScreenerFilterStoring: Sendable {
    func load() -> ScreenerFilters?
    func save(_ filters: ScreenerFilters)
    func loadPresets() -> [ScreenerPreset]
    func savePresets(_ presets: [ScreenerPreset])
}

public struct UserDefaultsScreenerFilterStore: ScreenerFilterStoring {
    private let key = "folio.screener.filters"
    private let presetsKey = "folio.screener.presets"

    public init() {}

    public func load() -> ScreenerFilters? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ScreenerFilters.self, from: $0) }
    }

    public func save(_ filters: ScreenerFilters) {
        UserDefaults.standard.set(try? JSONEncoder().encode(filters), forKey: key)
    }

    public func loadPresets() -> [ScreenerPreset] {
        UserDefaults.standard.data(forKey: presetsKey).flatMap { try? JSONDecoder().decode([ScreenerPreset].self, from: $0) } ?? []
    }

    public func savePresets(_ presets: [ScreenerPreset]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(presets), forKey: presetsKey)
    }
}

/// Forgets everything at the next start: demo data and tests.
public final class InMemoryScreenerFilterStore: ScreenerFilterStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var filters: ScreenerFilters?
    private var presets: [ScreenerPreset] = []

    public init() {}

    public func load() -> ScreenerFilters? { lock.withLock { filters } }
    public func save(_ filters: ScreenerFilters) { lock.withLock { self.filters = filters } }
    public func loadPresets() -> [ScreenerPreset] { lock.withLock { presets } }
    public func savePresets(_ presets: [ScreenerPreset]) { lock.withLock { self.presets = presets } }
}

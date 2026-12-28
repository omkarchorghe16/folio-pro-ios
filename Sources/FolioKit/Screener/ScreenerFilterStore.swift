import Foundation

/// Keeps the last filters of the stock screener on the phone, so that they are there at the next start.
public protocol ScreenerFilterStoring: Sendable {
    func load() -> ScreenerFilters?
    func save(_ filters: ScreenerFilters)
}

public struct UserDefaultsScreenerFilterStore: ScreenerFilterStoring {
    private let key = "folio.screener.filters"

    public init() {}

    public func load() -> ScreenerFilters? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ScreenerFilters.self, from: $0) }
    }

    public func save(_ filters: ScreenerFilters) {
        UserDefaults.standard.set(try? JSONEncoder().encode(filters), forKey: key)
    }
}

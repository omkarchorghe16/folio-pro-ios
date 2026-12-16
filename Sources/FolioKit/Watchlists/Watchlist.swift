import Foundation

public enum WatchlistMarket: String, CaseIterable, Codable, Sendable, Identifiable {
    case us = "US"
    case india = "INDIA"

    public var id: String { rawValue }
    public var title: String { self == .us ? "US" : "India" }

    /// How the portfolio API spells the market in its paths (`/portfolio-entries/India`).
    var portfolioPath: String { self == .us ? "US" : "India" }

    /// The portfolio API answers `US` and `India` (not `INDIA`), so any case is accepted.
    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let market = WatchlistMarket(rawValue: text.uppercased()) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown market \(text)"))
        }
        self = market
    }
}

public struct WatchlistItem: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let symbol: String
    public let name: String
    public let isFavorite: Bool

    public init(id: Int, symbol: String, name: String, isFavorite: Bool = false) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.isFavorite = isFavorite
    }
}

/// One watchlist from folio-portfolio-api (`GET /api/v1/watchlists?market=`), with all of its items.
public struct Watchlist: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let market: WatchlistMarket
    public let currency: String
    public let isFavorite: Bool
    public let items: [WatchlistItem]

    public init(id: Int, name: String, market: WatchlistMarket, currency: String, isFavorite: Bool = false, items: [WatchlistItem] = []) {
        self.id = id
        self.name = name
        self.market = market
        self.currency = currency
        self.isFavorite = isFavorite
        self.items = items
    }

    /// Favorite stocks first, then the others, each by symbol.
    public var sortedItems: [WatchlistItem] {
        items.sorted { left, right in
            left.isFavorite != right.isFavorite ? left.isFavorite : left.symbol < right.symbol
        }
    }

    public static func arranged(_ lists: [Watchlist]) -> [Watchlist] {
        lists.sorted { left, right in
            left.isFavorite != right.isFavorite ? left.isFavorite
                : left.name.localizedCaseInsensitiveCompare(right.name) == .orderedAscending
        }
    }
}

import Foundation

/// A price line for one stock, from `POST /api/market/us|india` (the backend merges several providers).
public struct Quote: Equatable, Sendable {
    public let symbol: String
    public let price: Double?
    public let change: Double?
    /// Percent, so 1.5 means +1.5%.
    public let changePercent: Double?
    public let companyName: String?
    public let asOf: Date?
    /// Every other value of the row, by the web's column key; only filled by a call with `details: true`.
    public let extras: [String: MarketValue]

    public init(symbol: String, price: Double? = nil, change: Double? = nil, changePercent: Double? = nil,
                companyName: String? = nil, asOf: Date? = nil, extras: [String: MarketValue] = [:]) {
        self.extras = extras
        self.symbol = symbol
        self.price = price
        self.change = change
        self.changePercent = changePercent
        self.companyName = companyName
        self.asOf = asOf
    }

    public enum Direction: Sendable { case up, down, flat }

    public var direction: Direction {
        guard let change, change != 0 else { return .flat }
        return change > 0 ? .up : .down
    }
}

extension Quote: Decodable {
    private struct Value<T: Decodable & Sendable>: Decodable, Sendable {
        let value: T?
        let asOf: Date?
    }

    private enum Keys: String, CodingKey { case symbol, price, change, changePercentage, companyName }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        symbol = try container.decode(String.self, forKey: .symbol)
        let priceValue = try container.decodeIfPresent(Value<Double>.self, forKey: .price)
        price = priceValue?.value
        asOf = priceValue?.asOf
        change = try container.decodeIfPresent(Value<Double>.self, forKey: .change)?.value
        changePercent = try container.decodeIfPresent(Value<Double>.self, forKey: .changePercentage)?.value
        companyName = try container.decodeIfPresent(Value<String>.self, forKey: .companyName)?.value
        extras = (try? MarketRow(from: decoder))?.data.values ?? [:]
    }
}

public struct QuoteBatch: Equatable, Sendable {
    public let quotes: [Quote]
    /// Symbols the backend is still refreshing; asking again shortly gives newer prices.
    public let refreshing: [String]
}

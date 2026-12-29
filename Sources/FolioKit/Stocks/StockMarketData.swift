import Foundation

/// One value of a market row: a number, a text or a yes/no.
public enum MarketValue: Equatable, Sendable, Decodable {
    case number(Double)
    case text(String)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let flag = try? container.decode(Bool.self) {
            self = .text(flag ? "Yes" : "No")
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else {
            self = .text(try container.decode(String.self))
        }
    }

    var number: Double? { if case let .number(value) = self { value } else { nil } }
    var text: String? { if case let .text(value) = self { value } else { nil } }
}

/// Everything the market feed has about one stock, keyed as the web app's watchlist columns.
public struct StockMarketData: Equatable, Sendable {
    public var values: [String: MarketValue]
    public var priceAsOf: Date?
    /// Where the company name came from.
    public var nameSource: String?

    public init(values: [String: MarketValue] = [:], priceAsOf: Date? = nil, nameSource: String? = nil) {
        self.values = values
        self.priceAsOf = priceAsOf
        self.nameSource = nameSource
    }

    public func number(_ key: String) -> Double? { values[key]?.number }
    public func text(_ key: String) -> String? { values[key]?.text }
}

/// A row of `POST /api/market/us|india`: `symbol` and then `{value, source, asOf}` fields; `company` holds more facts.
struct MarketRow: Decodable, Sendable {
    let symbol: String
    let data: StockMarketData

    private struct Key: CodingKey {
        let stringValue: String
        let intValue: Int? = nil
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    private struct Field<Value: Decodable & Sendable>: Decodable, Sendable {
        let value: Value?
        let source: String?
        let asOf: Date?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        symbol = try container.decode(String.self, forKey: Key(stringValue: "symbol"))
        var data = StockMarketData()
        // Company facts first, so that a field of the row itself wins.
        if let company = try? container.decodeIfPresent(Field<[String: MarketValue]>.self, forKey: Key(stringValue: "company")) {
            data.values = company.value ?? [:]
        }
        for key in container.allKeys where key.stringValue != "symbol" && key.stringValue != "company" {
            guard let field = try? container.decode(Field<MarketValue>.self, forKey: key), let value = field.value else { continue }
            data.values[key.stringValue] = value
            if key.stringValue == "price" { data.priceAsOf = field.asOf }
            if key.stringValue == "companyName" { data.nameSource = field.source }
        }
        self.data = data
    }
}

public protocol StockDataServicing: Sendable {
    /// Nil data when the feed has nothing for the symbol.
    func data(market: WatchlistMarket, symbol: String) async throws -> (data: StockMarketData?, isRefreshing: Bool)
}

/// One stock with its ratios and profile. The call reads data and changes nothing of the user's.
public struct StockDataService: StockDataServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func data(market: WatchlistMarket, symbol: String) async throws -> (data: StockMarketData?, isRefreshing: Bool) {
        let path = market == .us ? "/api/market/us" : "/api/market/india"
        let answer = try await client.post(Answer.self, path: path, body: Request(symbols: [symbol], details: true))
        return (answer.rows.first { $0.symbol == symbol }?.data, answer.refreshing?.contains(symbol) == true)
    }

    private struct Request: Encodable, Sendable { let symbols: [String]; let details: Bool }
    private struct Answer: Decodable, Sendable { let rows: [MarketRow]; let refreshing: [String]? }
}

public struct DemoStockDataService: StockDataServicing {
    public init() {}

    public func data(market: WatchlistMarket, symbol: String) async throws -> (data: StockMarketData?, isRefreshing: Bool) {
        // One symbol differs, so that a comparison has something to show.
        if symbol == "BBB" {
            return (StockMarketData(values: ["price": .number(48.5), "changePercentage": .number(-0.7), "peRatio": .number(11),
                                             "marketCap": .number(900_000_000), "sector": .text("Energy")]), false)
        }
        return (StockMarketData(values: [
            "price": .number(100), "changePercentage": .number(1.2), "dayLow": .number(95), "dayHigh": .number(105),
            "week52Low": .number(60), "week52High": .number(140), "open": .number(99), "peRatio": .number(21.5),
            "marketCap": .number(2_500_000_000), "sector": .text("Technology"),
            "description": .text("A made-up company for demos."),
        ]), false)
    }
}

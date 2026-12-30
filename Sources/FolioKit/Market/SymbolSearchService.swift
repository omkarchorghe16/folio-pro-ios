import Foundation

/// One match of a symbol search; `assetType` is how a holding stores it (`STOCK` or `ETF`).
public struct SymbolMatch: Equatable, Hashable, Identifiable, Sendable {
    public let symbol: String
    public let name: String
    public let assetType: String

    public var id: String { symbol }

    public init(symbol: String, name: String, assetType: String = "STOCK") {
        self.symbol = symbol
        self.name = name
        self.assetType = assetType
    }
}

public protocol SymbolSearchServicing: Sendable {
    /// `type` is `EQUITY` or `ETF`; nil for both.
    func search(market: WatchlistMarket, query: String, type: String?) async throws -> [SymbolMatch]
}

extension SymbolSearchServicing {
    public func search(market: WatchlistMarket, query: String) async throws -> [SymbolMatch] {
        try await search(market: market, query: query, type: nil)
    }
}

/// Type-ahead search over the US and NSE symbol lists of folio-market-feed-svc.
public struct SymbolSearchService: SymbolSearchServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    public func search(market: WatchlistMarket, query: String, type: String?) async throws -> [SymbolMatch] {
        let path = market == .us ? "/api/us/nasdaq/symbols" : "/api/india/nse/symbols"
        var parameters = ["query": query, "limit": "8"]
        parameters["type"] = type
        let found = try await client.get([Listed].self, path: path, query: parameters)
        return found
            // US symbols the price provider cannot quote, such as preferred shares (ABR$D), are left out.
            .filter { market == .india || $0.symbol.wholeMatch(of: /[A-Z0-9][A-Z0-9.\-]{0,19}/) != nil }
            .map { SymbolMatch(symbol: $0.symbol, name: String(($0.name ?? $0.symbol).prefix(160)),
                               assetType: $0.type == "ETF" ? "ETF" : "STOCK") }
    }

    private struct Listed: Decodable, Sendable { let symbol: String; let name: String?; let type: String }
}

public struct DemoSymbolSearchService: SymbolSearchServicing {
    public init() {}

    public func search(market: WatchlistMarket, query: String, type: String?) async throws -> [SymbolMatch] {
        [SymbolMatch(symbol: "CCC", name: "Gamma Ltd"), SymbolMatch(symbol: "BBB", name: "Beta Ltd")].filter { $0.symbol.localizedCaseInsensitiveContains(query) }
    }
}

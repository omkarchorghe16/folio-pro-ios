import Foundation

public protocol HoldingSectorFinding: Sendable {
    /// The sectors a stock belongs to, the best match first; empty when none is known.
    func sectors(of match: SymbolMatch, market: WatchlistMarket) async throws -> [String]
}

/// The rules of the web app (`sectors.service.ts`, `findSectorsOfStock`): the research sectors a US stock is listed under or the
/// person's watchlists that hold an Indian one; a stock listed under several leads with its industry, a US stock listed under
/// none or one with its own sector. The sector and industry come from the market feed's saved figures of the stock.
public struct HoldingSectorFinder: HoldingSectorFinding {
    private struct Listed: Decodable, Sendable { let id: Int; let sectorName: String }

    private let client: APIClient
    private let watchlists: any WatchlistsServicing
    private let stocks: any StockDataServicing

    public init(client: APIClient, userID: Int) {
        self.client = client
        watchlists = WatchlistsService(client: client, userID: userID)
        stocks = StockDataService(client: client)
    }

    public func sectors(of match: SymbolMatch, market: WatchlistMarket) async throws -> [String] {
        let listed = try await listed(match.symbol, market)
        if match.assetType == "ETF" {
            guard listed.isEmpty, market == .us else { return listed }
            // The general sector for ETFs, when the list has one.
            return try await SectorsService(client: client).listSectors(market: .us).map(\.name).filter { $0 == "ETF" }
        }
        if market == .india && listed.count < 2 { return listed }
        let data = try? await stocks.data(market: market, symbol: match.symbol).data
        guard let name = data?.text(listed.count > 1 ? "industry" : "sector"), !name.isEmpty else { return listed }
        return [name] + listed.filter { $0 != name }
    }

    private func listed(_ symbol: String, _ market: WatchlistMarket) async throws -> [String] {
        if market == .india {
            return try await watchlists.watchlists(market: market).filter { $0.holds(symbol) }.sorted { $0.id < $1.id }.map(\.name)
        }
        return try await client.get([Listed].self, path: "/api/stocks", query: ["ticker": symbol])
            .sorted { $0.id < $1.id }.map(\.sectorName).filter { $0 != "TOP" }
    }
}

public struct DemoHoldingSectorFinder: HoldingSectorFinding {
    public init() {}
    public func sectors(of match: SymbolMatch, market: WatchlistMarket) async throws -> [String] { ["Banks"] }
}

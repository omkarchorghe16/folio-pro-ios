import Foundation
import Testing
@testable import FolioKit

/// Reads the real Dev backends once. Skipped unless FOLIO_LIVE=1; set FOLIO_DEV_HOST to the Mac's host:port
/// (default localhost:8090). Only reads: it never changes data.
struct LiveSectorsTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FOLIO_LIVE"] == "1"))
    func theRealBackendsAnswerAndDecode() async throws {
        let host = ProcessInfo.processInfo.environment["FOLIO_DEV_HOST"] ?? "localhost:8090"
        let url = try #require(EnvironmentSettings(devHost: host).baseURL)
        let client = APIClient(baseURL: url)
        #expect(try await client.getText(path: "/healthz") == "ok")

        let service = SectorsService(client: client)
        for market in ResearchMarket.allCases {
            let sectors = try await service.listSectors(market: market)
            #expect(!sectors.isEmpty)
            let favorites = try await service.favoriteSectorIDs(market: market)
            let order = try await service.sectorOrder(market: market)
            #expect(favorites.isSubset(of: Set(sectors.map(\.id))))
            #expect(!order.isEmpty)
            let lists = try await WatchlistsService(client: client)
                .watchlists(market: market == .us ? .us : .india)
            #expect(!lists.isEmpty)
            // Reads only: the decoded figures are never printed or stored.
            let portfolio = PortfolioService(client: client)
            let walletMarket = market == .us ? WatchlistMarket.us : .india
            _ = try await portfolio.summary(market: walletMarket)
            _ = try await portfolio.holdings(market: walletMarket)
            // One symbol, read only: the quote call changes nothing of the user's.
            let symbol = market == .us ? "AAPL" : "RELIANCE"
            let batch = try await MarketDataService(client: client).quotes(market: lists[0].market, symbols: [symbol])
            #expect(batch.quotes.first?.price != nil)
        }
    }
}

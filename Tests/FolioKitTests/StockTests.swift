import Foundation
import Testing
@testable import FolioKit

private struct FakeSymbols: SymbolSearchServicing {
    var failsIndia = false
    func search(market: WatchlistMarket, query: String, type: String?) async throws -> [SymbolMatch] {
        if market == .india && failsIndia { throw APIError.network("down") }
        return market == .us
            ? [SymbolMatch(symbol: "XAB", name: "Other - Common Stock"), SymbolMatch(symbol: "AB", name: "Exact Co - Common Stock")]
            : [SymbolMatch(symbol: "ABC", name: "Prefix Ltd")]
    }
}

@MainActor
struct StockSearchTests {
    @Test func ranksBothMarketsAndCleansNames() async {
        let model = StockSearchViewModel(symbols: FakeSymbols())
        model.query = " ab "
        await model.search()
        #expect(model.matches.map(\.symbol) == ["AB", "ABC", "XAB"])
        #expect(model.matches[0].name == "Exact Co" && model.note == nil)
        model.query = ""
        await model.search()
        #expect(model.matches.isEmpty)
    }

    @Test func aMarketThatFailsIsNamed() async {
        let model = StockSearchViewModel(symbols: FakeSymbols(failsIndia: true))
        model.query = "ab"
        await model.search()
        #expect(model.matches.count == 2 && model.note == "India symbols could not be searched.")
    }

    @Test func stockSearchAsksForEquitiesOnly() async throws {
        let transport = StubTransport(json: "[]")
        let service = SymbolSearchService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
        _ = try await service.search(market: .india, query: "a", type: "EQUITY")
        #expect(transport.requests.first?.url?.query?.contains("type=EQUITY") == true)
    }
}

private let rowJSON = """
{"rows":[{"symbol":"AAA",
 "price":{"value":110,"source":"Finnhub","asOf":"2026-12-16T03:30:19.852810Z"},
 "dayLow":{"value":100},"dayHigh":{"value":120},"week52Low":{"value":50},"week52High":{"value":50},
 "marketCap":{"value":5210374988000},"companyName":{"value":"Alpha Inc.","source":"FMP"},
 "company":{"value":{"dividendYield":0.4,"fnoListed":true,"peRatio":1}},"peRatio":{"value":37.2334}}],
 "refreshing":[]}
"""

private struct FakeLists: WatchlistsServicing {
    func add(symbol: String, name: String, to list: Watchlist) async throws -> [WatchlistItem] { [] }
    func remove(symbol: String, from list: Watchlist) async throws {}
    func setStockFavorite(market: WatchlistMarket, symbol: String, isFavorite: Bool) async throws {}
    func setListFavorite(id: Int, isFavorite: Bool) async throws {}
    func saveListOrder(market: WatchlistMarket, ids: [Int]) async throws {}
    func watchlists(market: WatchlistMarket) async throws -> [Watchlist] {
        [Watchlist(id: 1, name: "Ideas", market: market, currency: "INR",
                   items: [WatchlistItem(id: 1, symbol: "AAA.NS", name: "Saved name")])]
    }
}

@MainActor
struct StockPageTests {
    private func model(_ market: WatchlistMarket, _ transport: StubTransport) -> StockPageViewModel {
        let client = APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
        return StockPageViewModel(stock: StockRef(market: market, symbol: "AAA", name: "Listed"),
                                  stockData: StockDataService(client: client), watchlists: FakeLists(), repollDelay: .zero)
    }

    @Test func showsFiguresRangesAndTheListsThatHoldIt() async {
        let transport = StubTransport(json: rowJSON)
        let page = model(.us, transport)
        await page.load()

        #expect(page.state == .loaded && page.name == "Alpha Inc.")
        let figures = page.figureGroups.flatMap(\.figures)
        #expect(figures.first { $0.label == "Market Cap" }?.value == "$5.21T")
        #expect(figures.first { $0.label == "P/E" }?.value == "37.23")
        #expect(figures.first { $0.label == "Dividend yield" }?.value == "0.40%")
        // The 52-week low equals the high, so only today's range is shown.
        #expect(page.ranges == [PriceRange(label: "Today", low: 100, high: 120, percent: 50)])
        #expect(page.data?.priceAsOf != nil)
        #expect(transport.requests.first?.url?.path == "/api/market/us")
    }

    @Test func inIndiaTheSavedNameStaysAndTheSuffixIsIgnored() async {
        let page = model(.india, StubTransport(json: rowJSON))
        await page.load()
        #expect(page.watchlistNames == ["Ideas"] && page.name == "Saved name")
        #expect(StockFigures.money(12_345_000_000, market: .india) == "₹1,234 Cr")
    }

    @Test func aRefreshingValueIsAskedAgainAndAFailureIsReported() async {
        let transport = StubTransport([.init(body: Data(#"{"rows":[],"refreshing":["AAA"]}"#.utf8)),
                                       .init(body: Data(rowJSON.utf8))])
        let page = model(.us, transport)
        await page.load()
        #expect(transport.requests.count == 2 && page.data?.number("price") == 110)

        let failing = model(.us, StubTransport(json: "{}", status: 500))
        await failing.load()
        guard case .failed = failing.state else { Issue.record("expected failure"); return }
    }

    @Test func researchLinksFollowTheMarket() {
        let us = ResearchLinks.links(market: .us, symbol: "AAA", name: "Alpha & Co", exchange: "NYSE")
        #expect(us.map(\.name) == ["Yahoo Finance", "TradingView", "Finviz", "Google Finance", "Google image search"])
        #expect(us.allSatisfy { $0.icon?.hasPrefix("site-") == true })
        #expect(us[3].url.absoluteString.hasSuffix("AAA:NYSE"))
        #expect(us[4].url.absoluteString.contains("q=AAA+Alpha%20%26%20Co+business"))
        let india = ResearchLinks.links(market: .india, symbol: "M&M", name: "M&M", exchange: nil)
        #expect(india[0].url.absoluteString == "https://in.tradingview.com/symbols/NSE-M%26M/")
        #expect(india.last?.url.absoluteString.contains("q=M%26M+business") == true)
        #expect(india.map(\.name) == ["TradingView", "Screener", "Finology", "Google image search"])
        let fund = ResearchLinks.links(market: .india, symbol: "GGG", name: "", exchange: nil, isEtf: true)
        #expect(fund.map(\.name) == ["TradingView", "Screener", "ETF Screen", "Zerodha", "Google image search"])
        #expect(us.last?.switchKey == "link-us-google-images" && india[2].switchKey == "link-india-stock-finology")
        #expect(fund[2].switchKey == "link-india-etf-etf-screen")
        let usFund = ResearchLinks.links(market: .us, symbol: "AAA", name: "", exchange: nil, isEtf: true)
        #expect(usFund.map(\.name) == us.map(\.name) && usFund[2].switchKey == "link-us-etf-finviz")
    }

    @Test func aFundOpensByItsPageNameOrItsIsin() {
        let links = ResearchLinks.fundLinks(slug: "alpha-fund-direct-growth", isin: "INF000000001")
        #expect(links.map(\.url.absoluteString) == ["https://groww.in/mutual-funds/alpha-fund-direct-growth",
                                                    "https://coin.zerodha.com/mf/fund/INF000000001",
                                                    "https://www.5paisa.com/mutual-funds/alpha-fund-direct-growth",
                                                    "https://cleartax.in/mutual-funds/fund/alpha-fund-direct-growth/INF000000001"])
        #expect(links.map(\.switchKey) == ["link-fund-groww", "link-fund-zerodha", "link-fund-5paisa", "link-fund-cleartax"])
        #expect(ResearchLinks.fundLinks(slug: nil, isin: "INF000000001").map(\.name) == ["Zerodha Coin"])
        #expect(ResearchLinks.fundLinks(slug: "", isin: nil).isEmpty)
    }
}

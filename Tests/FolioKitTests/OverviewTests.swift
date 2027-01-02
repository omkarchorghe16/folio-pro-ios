import Foundation
import Testing
@testable import FolioKit

struct OverviewRulesTests {
    private func price(_ symbol: String, _ change: Double?, _ day: String = "2026-12-30") -> SavedPrice {
        SavedPrice(symbol: symbol, price: 10, changePercentage: change, priceDate: day)
    }

    @Test func moversAreOfTheDayMostPricesAreOf() {
        let movers = PriceMovers([price("AAA", 1), price("BBB", 3), price("CCC", -2), price("DDD", 0), price("EEE", nil),
                                  price("OLD", 50, "2026-12-01")])
        #expect(movers.day == "2026-12-30")
        #expect(movers.risers.map(\.symbol) == ["BBB", "AAA"] && movers.fallers.map(\.symbol) == ["CCC"])
        #expect(PriceMovers([price("AAA", 1, "2026-12-29"), price("BBB", 1)]).day == "2026-12-30", "the newer day when two are as common")
        #expect(PriceMovers([]).day == nil)
        #expect(PriceMovers((1...9).map { price("S\($0)", Double($0)) }).risers.count == 5)
    }

    @Test func ipoCardsHoldWhatIsComingAndLeaveOutEmptyOnes() throws {
        let today = try #require(Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 10, hour: 15)))
        func ipo(_ id: String, _ status: String, _ date: String?, end: String? = nil, size: Double? = nil) -> IpoListing {
            IpoListing(id: id, name: id, status: status, date: date, endDate: end, offerSize: size)
        }
        let us = IpoView.cards(.us, lists: [
            "expected": [ipo("late", "expected", "2027-01-20", size: 9), ipo("past", "expected", "2027-01-05", size: 99),
                         ipo("open date", "expected", nil), ipo("today", "expected", "2027-01-10", size: 5)],
            "priced": [ipo("older", "priced", "2026-12-01"), ipo("newer", "priced", "2026-12-20")],
        ], today: today)
        #expect(us.map(\.heading) == ["Coming next", "Biggest coming", "Recently priced"])
        #expect(us.map { $0.ipos.map(\.id) } == [["today", "late", "open date"], ["late", "today"], ["newer", "older"]])
        let india = IpoView.cards(.india, lists: ["open": [ipo("b", "open", "2027-01-08", end: "2027-01-14"),
                                                           ipo("a", "open", "2027-01-09", end: "2027-01-12")]], today: today)
        #expect(india.map(\.heading) == ["Open now, closing soonest first"] && india[0].ipos.map(\.id) == ["a", "b"])
    }

    @Test func ratingsAreWordsWithAColour() {
        let analysis = LatestAnalysis(kind: .etf, key: "AAA", attractiveness: "HIGH", riskLevel: "VERY_HIGH")
        #expect(analysis.ratings == [OverviewRating(text: "Attractiveness: High", tone: .good), OverviewRating(text: "Risk: Very high", tone: .bad)])
        #expect(LatestAnalysis(kind: .ipo, key: "1").ratings.isEmpty)
    }
}

@MainActor
struct OverviewModelTests {
    private func service(_ transport: StubTransport) -> OverviewService {
        OverviewService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
    }

    private static let analyses = """
    [{"kind":"ETF","key":"GGG","provider":"GEMINI","generatedAt":"2026-12-30T10:00:00.123456Z","attractiveness":"HIGH","summary":"Short."},
     {"kind":"ETF_TYPE","key":"gold","provider":"GROQ","generatedAt":"2026-12-29T10:00:00Z"},
     {"kind":"ETF","key":"GONE","provider":"GROQ","generatedAt":"2026-12-28T10:00:00Z"},
     {"kind":"SOMETHING_NEW","key":"1","provider":"GROQ","generatedAt":"2026-12-28T10:00:00Z"}]
    """

    @Test func loadsAnalysesAndPricesAndListsOnlyWhatThePageHas() async throws {
        let transport = StubTransport(byPath: [
            "/api/analyses/latest": .init(body: Data(Self.analyses.utf8)),
            "/api/market/us/saved-prices": .init(body: Data(#"[{"symbol":"GGG","price":41.5,"changePercentage":1.2,"priceDate":"2026-12-30"}]"#.utf8)),
        ])
        let model = OverviewModel(area: .etfs, service: service(transport))
        await model.load(market: .us, symbols: ["GGG", "DDD"])
        #expect(model.prices["GGG"]?.price == 41.5 && model.movers.risers.count == 1 && !model.isLoading)

        let etfs = EtfViewModel(service: DemoEtfCatalogService(), marketData: DemoMarketDataService())
        await etfs.load()
        let rows = model.rows(etfs.overview)
        #expect(rows.map(\.title) == ["GGG · Gamma Gold", "Gold"])
        #expect(rows.last?.subject == .etfType(name: "Gold", market: .us, symbols: ["GGG"]))
        #expect(etfs.related(to: try #require(rows.last?.subject)).map(\.title) == ["GGG"])

        let sent = try #require(transport.requests.first { $0.url?.path == "/api/analyses/latest" }?.url?.query())
        #expect(sent.contains("area=ETFS") && sent.contains("market=US"))
        let body = try #require(transport.requests.first { $0.httpMethod == "POST" }?.httpBody)
        #expect(String(decoding: body, as: UTF8.self) == #"{"symbols":["DDD","GGG"]}"#, "sorted, so that the saved copy is found again")
    }

    @Test func onePartCanFailWithoutTheOther() async {
        let transport = StubTransport(byPath: ["/api/analyses/latest": .init(body: Data(Self.analyses.utf8)),
                                               "/api/market/india/saved-prices": .init(status: 500)])
        let model = OverviewModel(area: .etfs, service: service(transport))
        await model.load(market: .india, symbols: ["AAA"])
        #expect(model.latest.count == 4 && model.latestProblem == nil && model.pricesProblem != nil)
    }

    @Test func manyTickersAreAskedForInParts() async throws {
        let transport = StubTransport(json: "[]")
        _ = try await service(transport).savedPrices(market: .us, symbols: (1...501).map { "S\($0)" })
        #expect(transport.requests.count == 2)
    }

    @Test func savedPricesCanBeReadWithoutTheServer() throws {
        func key(_ path: String) -> String? {
            var request = URLRequest(url: URL(string: "http://mac.local:8090\(path)")!)
            request.httpMethod = "POST"
            return ResponseCache.key(for: request)
        }
        #expect(key("/api/market/us/saved-prices") != nil && key("/api/etfs/us/analysis") == nil)
    }

    @Test func theOtherPagesOpenTheirAnalyses() async {
        let overview = DemoOverviewService()
        let sectors = SectorsViewModel(service: DemoSectorsService())
        await sectors.load()
        #expect(sectors.favorites.map(\.id) == [3, 1] && sectors.notAnalysed.map(\.id) == [2, 4])
        let found = (try? await overview.latestAnalyses(area: .sectors, market: .us)) ?? []
        #expect(found.compactMap(sectors.overview).map(\.subject) == [
            .sector(id: 3, name: "Artificial Intelligence", market: .us),
            .industry(id: 11, sectorID: 1, name: "Example industry", market: .us)])
        #expect(found.compactMap(sectors.overview).last?.title == "Aerospace & Defence › Example industry")

        let crypto = CryptoViewModel(service: DemoCryptoCatalogService())
        await crypto.load()
        let coins = ((try? await overview.latestAnalyses(area: .crypto, market: .us)) ?? []).compactMap(crypto.overview)
        #expect(coins.map(\.title) == ["AAA · Alpha Coin", "Layer 1"])
        #expect(crypto.related(to: coins[1].subject).map(\.title) == ["Alpha Coin", "Beta Coin"])

        let ipos = IpoViewModel(service: DemoIpoService())
        await ipos.load()
        let listed = ((try? await overview.latestAnalyses(area: .ipos, market: .us)) ?? []).compactMap(ipos.overview)
        #expect(listed.map(\.subject) == [.ipo(market: .us, id: "DEMO", name: "Demo Robotics")])
    }
}

import Foundation
import Testing
@testable import FolioKit

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func service(_ transport: StubTransport) -> ScreenerService {
    ScreenerService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
}

private let sectorsJSON = #"[{"id":4,"name":"Technology","description":null,"builtIn":true,"savedProviders":[],"lastGeneratedAt":null}]"#
private let industriesJSON = #"[{"id":40,"name":"Software","description":null,"builtIn":true,"savedProviders":[],"lastGeneratedAt":null}]"#
private let screenJSON = """
{"market":"US","provider":"GEMINI","model":"m","generatedAt":"2026-12-16T03:30:19.852810Z",
 "content":{"summary":"Two fits.","notes":"Check them.",
  "stocks":[{"symbol":"NASDAQ:AAA","name":"Alpha Corp","sector":"Technology","industry":"Software","marketCap":"Large cap",
             "peRatio":18.4,"roePercent":22,"debtToEquity":null,"dividendYield":1.5,"reason":"Steady."},
            {"symbol":"not a ticker","name":"Odd","reason":"Odd one."}]}}
"""

struct ScreenerModelTests {
    @Test func filtersCountOnlyTheChosenOnesAndKeepTheTextsInsideTheBackendRules() throws {
        var filters = ScreenerFilters(market: .india)
        #expect(filters.chosenCount == 0)
        filters.sector = "Technology"
        filters.set("Above 15%", for: .roe)
        filters.idea = "  "
        #expect(filters.chosenCount == 2 && filters.value(of: .roe) == "Above 15%")
        #expect(ScreenerFilters.cleanIdea("cash <rich>; \"dividends\" 💰!") == "cash <rich>; dividends ")
        #expect(ScreenerFilters.cleanIdea(String(repeating: "a", count: 400)).count == 150)
        let body = String(decoding: try JSONEncoder().encode(filters), as: UTF8.self)
        #expect(body.contains(#""market":"INDIA""#) && body.contains(#""roe":"Above 15%""#) && body.contains(#""idea":"  ""#))
        filters.clear()
        #expect(filters.chosenCount == 0 && filters.market == .india)
    }

    @Test func aScreenReadsFiguresAndLeavesOutWhatTheAIDidNotKnow() async throws {
        let result = try await service(StubTransport(json: screenJSON)).screen(ScreenerFilters())
        #expect(result.providerName == "Gemini" && result.generatedAt != nil && result.stocks.count == 2)
        let first = result.stocks[0]
        #expect(first.figures == "Large cap · P/E 18.4 · ROE 22% · Yield 1.5%")
        #expect(first.place == "Technology · Software")
        #expect(first.reference(market: .us) == StockRef(market: .us, symbol: "AAA", name: "Alpha Corp"))
        #expect(result.stocks[1].figures.isEmpty && result.stocks[1].reference(market: .us) == nil)
    }
}

struct ScreenerServiceTests {
    @Test func savedScreensArePostedWithoutQuotaAndAScreenWaitsLonger() async throws {
        let transport = StubTransport([reply("[\(screenJSON)]"), reply(screenJSON)])
        let api = service(transport)
        var filters = ScreenerFilters(market: .us)
        filters.sector = "Technology"
        let saved = try await api.saved(filters)
        #expect(saved.count == 1)
        let first = try #require(transport.requests.first)
        #expect(first.httpMethod == "POST" && first.url?.path == "/api/screener/saved" && first.timeoutInterval == 30)

        let made = try await api.screen(filters)
        #expect(made.provider == "GEMINI")
        let second = try #require(transport.requests.last)
        #expect(second.url?.absoluteString == "http://mac.local:8090/api/screener?provider=AUTO" && second.timeoutInterval == 150)
        #expect(String(decoding: second.httpBody ?? Data(), as: UTF8.self).contains(#""sector":"Technology""#))
    }

    @Test func sectorsAndIndustriesComeFromTheResearchEndpoints() async throws {
        let transport = StubTransport([reply(sectorsJSON), reply(industriesJSON)])
        let api = service(transport)
        #expect(try await api.sectors(market: .india).map(\.name) == ["Technology"])
        #expect(try await api.industries(sectorID: 4, market: .india).map(\.name) == ["Software"])
        #expect(transport.requests.map { $0.url?.absoluteString } == [
            "http://mac.local:8090/api/research/sectors?market=INDIA",
            "http://mac.local:8090/api/research/sectors/4/industries?market=INDIA",
        ])
    }
}

@MainActor
struct ScreenerViewModelTests {
    private func loaded(_ replies: [StubTransport.Reply]) async -> (ScreenerViewModel, StubTransport) {
        let transport = StubTransport([reply(sectorsJSON), reply("[\(screenJSON)]")] + replies)
        let model = ScreenerViewModel(service: service(transport))
        await model.load()
        return (model, transport)
    }

    @Test func loadingReadsTheSectorsAndTheSavedScreen() async {
        let (model, transport) = await loaded([])
        #expect(model.sectors.map(\.name) == ["Technology"] && model.shown?.stocks.count == 2)
        #expect(transport.requests.map { $0.url?.path } == ["/api/research/sectors", "/api/screener/saved"])
    }

    @Test func choosingASectorLoadsItsIndustriesAndReadsTheSavedScreenAgain() async {
        let (model, transport) = await loaded([reply(industriesJSON), reply("[]")])
        await model.setSector("Technology")
        #expect(model.industries.map(\.name) == ["Software"] && model.results.isEmpty)
        #expect(model.filters.sector == "Technology")
        await model.setIndustry("Software")
        #expect(model.filters.industry == "Software")
        #expect(transport.requests.map { $0.url?.path }.suffix(3) == ["/api/research/sectors/4/industries", "/api/screener/saved", "/api/screener/saved"])
    }

    @Test func switchingTheMarketClearsTheFiltersAndReloads() async {
        let (model, transport) = await loaded([reply(sectorsJSON), reply("[]")])
        await model.setChoice("Above 10%", for: .roe)
        await model.setMarket(.india)
        #expect(model.filters.market == .india && model.filters.chosenCount == 0 && model.results.isEmpty)
        #expect(transport.requests.contains { $0.url?.query == "market=INDIA" })
    }

    @Test func aNewScreenReplacesTheShownOneAndAFailureKeepsIt() async {
        let groq = screenJSON.replacingOccurrences(of: "GEMINI", with: "GROQ")
        let (model, _) = await loaded([reply("[]"), reply(groq), reply(#"{"detail":"Slow down"}"#, status: 429)])
        await model.setChoice("Above 10%", for: .roe)
        await model.screen()
        #expect(model.results.map(\.provider) == ["GROQ"] && model.shown?.provider == "GROQ" && !model.isScreening)
        await model.screen()
        #expect(model.message == "Slow down" && model.results.map(\.provider) == ["GROQ"])
    }

    private var todayJSON: String {
        screenJSON.replacingOccurrences(of: "2026-12-16T03:30:19.852810Z", with: Date().formatted(.iso8601))
    }

    @Test func aScreenOfTodayIsNotAskedForAgainExceptByAnAdmin() async {
        let (model, transport) = await loaded([reply("[\(todayJSON)]"), reply(screenJSON)])
        #expect(!model.isBlocked(isAdmin: false), "the saved one is older")
        await model.setChoice("Above 10%", for: .roe)
        #expect(model.isBlocked(isAdmin: false) && !model.isBlocked(isAdmin: true))
        await model.screen()
        #expect(transport.requests.last?.url?.path == "/api/screener/saved")
        await model.screen(isAdmin: true)
        #expect(transport.requests.last?.url?.path == "/api/screener")
    }

    @Test func freeWordsReadTheSavedScreenBeforeAsking() async {
        let (model, transport) = await loaded([reply("[\(todayJSON)]")])
        model.setIdea("cash rich")
        #expect(!model.isBlocked(isAdmin: false))
        await model.screen()
        #expect(transport.requests.last?.url?.path == "/api/screener/saved" && model.isBlocked(isAdmin: false))
    }
}

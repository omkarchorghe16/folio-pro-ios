import Foundation
import Testing
@testable import FolioKit

private func json(_ text: String) throws -> JSONValue {
    try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
}

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func service(_ transport: StubTransport) -> AnalysisService {
    AnalysisService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
}

private let written = """
{"analyses":[{"provider":"GEMINI","model":"m","generatedAt":"2026-12-16T03:30:19.852810Z","content":{"summary":"Short."}}],
 "pending":[],"failures":[]}
"""
private let stock = AnalysisSubject.stock(StockRef(market: .india, symbol: "AAA", name: "Alpha"))
private let sector = AnalysisSubject.sector(id: 3, name: "Energy", market: .us)

struct AnalysisReportTests {
    @Test func stockPartsBecomeSectionsAndMissingOnesAreLeftOut() throws {
        let sections = AnalysisReport.stock(try json("""
        {"summary":"Short.","business":null,"verdict":{"riskLevel":"VERY_HIGH","watch":["Margins"]},
         "segments":[{"name":"Cloud","percent":40}],"peers":[{"name":"Beta","symbol":"NSE:BBB.NS","comparison":"Larger"}]}
        """))
        #expect(sections.map(\.title) == ["Summary", "Verdict", "Revenue split", "Peers", "Watch"])
        #expect(sections[1].lines[0].text == "Very high" && sections[2].lines[0].facts == [ReportFact(label: nil, value: "40%")])
        #expect(sections[3].lines[0].symbol == "BBB")
        #expect(Set(sections.flatMap(\.lines).map(\.id)).count == 5)
    }

    @Test func sectorPartsAndNarration() throws {
        let sections = AnalysisReport.sector(try json("""
        {"summary":"Big.","marketSize":{"unit":"USD bn","points":[{"year":2027,"value":12,"forecast":true}]},
         "swot":{"strengths":["Scale","Data"]},"companies":[{"name":"Alpha","symbol":"NYSE:AAA"}],
         "competition":{"fiveForces":[{"force":"RIVALRY","rating":"HIGH"}]},
         "outlook":{"verdict":{"attractiveness":"LOW","biggestRisk":"Price"}}}
        """))
        #expect(sections.map(\.title) == ["Overview", "Verdict", "Market size", "Leading companies", "Five forces", "SWOT"])
        #expect(sections[2].lines[0].title == "2027 (forecast)")
        #expect(sections[4].lines[0].title == "Rivalry" && sections[4].lines[0].facts == [ReportFact(label: "Rating", value: "High")])
        let narration = AnalysisReport.narration(subject: "Energy", sections: sections)
        #expect(narration[0].text.hasPrefix("Energy analysis. These are AI-generated"))
        #expect(narration[1].text == "Overview." && narration[2].text == "Big.")
    }
}

struct FetchBlockTests {
    @Test func goesByTheCalendarDayAndNeverStopsAnAdmin() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 0, minute: 10)))
        func block(_ minutes: Double, isAdmin: Bool = false) -> String? {
            AIAnswers.fetchBlock(generatedAt: now.addingTimeInterval(minutes * 60), isAdmin: isAdmin, now: now, calendar: calendar)
        }
        #expect(block(-5) != nil && block(-15) == nil, "ten past midnight: yesterday is over")
        #expect(block(-5, isAdmin: true) == nil)
        #expect(AIAnswers.fetchBlock(generatedAt: nil, isAdmin: false) == nil)
    }
}

@MainActor
struct AnalysisViewModelTests {
    @Test func savedOnesAreReadWithoutAskingAProvider() async {
        let transport = StubTransport(json: written)
        let model = AnalysisViewModel(subject: stock, service: service(transport))
        await model.load()
        #expect(model.state == .loaded && model.sections.map(\.title) == ["Summary"])
        #expect(model.shown?.generatedAt != nil)
        #expect(transport.requests.map { $0.httpMethod } == ["GET"])
        #expect(transport.requests[0].url?.absoluteString == "http://mac.local:8090/api/stocks/india/analysis?symbol=AAA")
    }

    @Test func generatingAsksAgainUntilWritten() async {
        let transport = StubTransport([reply(#"{"analyses":[],"pending":["GEMINI"]}"#), reply(written)])
        let model = AnalysisViewModel(subject: sector, service: service(transport), pollDelay: .zero)
        await model.generate()
        #expect(!model.isWriting && model.analyses.count == 1)
        #expect(transport.requests.map { $0.httpMethod } == ["POST", "GET"])
        #expect(transport.requests[0].url?.path == "/api/research/sectors/3/analyses")
        #expect(transport.requests[0].url?.query?.contains("provider=AUTO") == true)
    }

    @Test func theShownAnalysisCanBeSharedAsText() async {
        let empty = AnalysisViewModel(subject: stock, service: service(StubTransport(json: #"{"analyses":[],"pending":[],"failures":[]}"#)))
        await empty.load()
        #expect(empty.shareText == nil, "nothing to share before an analysis is saved")

        let model = AnalysisViewModel(subject: stock, service: service(StubTransport(json: written)))
        await model.load()
        let text = model.shareText ?? ""
        #expect(text.hasPrefix("Alpha\nWritten by Gemini on "))
        #expect(text.contains("SUMMARY") && text.contains("- Short."))
        #expect(text.hasSuffix("Not investment advice."))
    }

    @Test func failuresAreExplained() async {
        let quota = AnalysisViewModel(subject: stock, service: service(StubTransport(json:
            #"{"analyses":[],"pending":[],"failures":[{"provider":"GEMINI","message":"Quota used up."}]}"#)))
        await quota.generate()
        #expect(quota.message == "The AI analysis could not be written. Please try again in a little while. Quota used up." && quota.shown == nil)

        let down = AnalysisViewModel(subject: sector, service: service(StubTransport(json: "{}", status: 500)))
        await down.load()
        guard case .failed = down.state else { Issue.record("expected failure"); return }
    }

    @Test func demoDataHasAnAnalysis() async {
        let model = AnalysisViewModel(subject: sector, service: DemoAnalysisService())
        await model.load()
        #expect(model.sections.contains { $0.title == "Leading companies" })
        #expect(sector.market == .us && sector.title == "Energy" && stock.title == "Alpha")
    }
}

struct OpenSectionsTests {
    @Test func openSectionsAndNewsFollowTheFixedParts() throws {
        let content = try json("""
        {"summary":"Short.",
         "sections":[{"title":"Customers","text":"Mostly global.","bullets":["Retail"],"columns":["Region","Share"],
                      "rows":[{"cells":["Asia","40%"]},{"cells":["Europe","25%"]}]},
                     {"title":"Summary","text":"Again.","bullets":[],"columns":[],"rows":[]},
                     {"title":"Empty","text":"","bullets":[],"columns":[],"rows":[]}],
         "news":[{"date":"2026-12-18","headline":"Alpha wins a deal","publisher":"Wire"},{"date":"","headline":"","publisher":"x"}]}
        """)
        let fixed = AnalysisReport.stock(content)
        let extra = AnalysisReport.openSections(content, after: fixed)
        #expect(extra.map(\.title) == ["Customers", "Summary (more)", "News"])
        #expect(extra[0].lines.count == 4 && extra[0].lines[0].text == "Mostly global." && extra[0].lines[1].text == "Retail")
        #expect(extra[0].lines[2].title == "Asia" && extra[0].lines[2].text == "Share: 40%")
        #expect(extra[2].lines.count == 1 && extra[2].lines[0].title == "Alpha wins a deal"
                && extra[2].lines[0].text == "Wire · 2026-12-18")
        let ids = (fixed + extra).flatMap(\.lines).map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @MainActor @Test func aStockAnalysisShowsThemAndOtherSubjectsDoNot() async throws {
        let body = """
        {"analyses":[{"provider":"GEMINI","model":"m","generatedAt":"2026-12-16T03:30:19.852810Z",
          "content":{"summary":"Short.","sections":[{"title":"Partners","text":"Many.","bullets":[],"columns":[],"rows":[]}]}}],
         "pending":[],"failures":[]}
        """
        let stockModel = AnalysisViewModel(subject: stock, service: service(StubTransport(json: body)))
        await stockModel.load()
        #expect(stockModel.sections.map(\.title) == ["Summary", "Partners"])
        let coin = AnalysisViewModel(subject: .coin(name: "Alpha", symbol: "AAA"), service: service(StubTransport(json: body)))
        await coin.load()
        #expect(coin.sections.map(\.title) == ["Summary"])
    }

    @Test func shortDetailsAreChipsAndSentencesAreParagraphs() throws {
        let sections = AnalysisReport.sector(try json("""
        {"risks":[{"title":"Rates","detail":"Higher rates raise the cost of money for every borrower in the sector. Demand may slow."}],
         "outlook":{"riskMap":[{"risk":"Supply","level":"MEDIUM","detail":"Short."}]},
         "industries":[{"name":"Chips","outlook":"POSITIVE","growthPercent":12,"description":"Makes the parts."}]}
        """))
        let risk = sections.first { $0.title == "Risks" }?.lines[0]
        #expect(risk?.facts.isEmpty == true)
        #expect(risk?.text.hasPrefix("Higher rates raise") == true)
        let map = sections.first { $0.title == "Risk map" }?.lines[0]
        #expect(map?.facts == [ReportFact(label: "Level", value: "Medium")] && map?.text == "Short.")
        let industry = sections.first { $0.title == "Industries" }?.lines[0]
        #expect(industry?.facts.map(\.display) == ["Outlook: Positive", "Growth: 12%"] && industry?.text == "Makes the parts.")
        #expect(industry?.spoken.contains("Outlook Positive") == true)
    }
}

import Foundation
import Testing
@testable import FolioKit

struct ReadingOrderTests {
    private func json(_ text: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }

    /// The same examples as the web app's `reading-stage.spec.ts`.
    @Test(arguments: [
        ("What each product and service earns", ReadingStage.business), ("Business model: how money flows", .business),
        ("Customers & partnerships", .business), ("Earnings: actual vs expected", .numbers),
        ("Profitability & returns vs peers", .numbers), ("Balance sheet & cash flow health", .numbers),
        ("Competitors & moat", .position), ("Valuation: how is the market pricing it?", .price),
        ("Future growth opportunities", .growth), ("Business risks: what can go wrong?", .risk),
        ("The opposite side: who gains if this company fails?", .risk), ("How to own it: funds holding this stock", .more),
    ]) func titlesHaveTheStageOfTheWeb(title: String, stage: ReadingStage) {
        #expect(ReadingStage.of(title: title) == stage)
    }

    @MainActor @Test func aStockReadsFromTheBusinessToThePriceToTheRisks() async throws {
        let body = """
        {"analyses":[{"provider":"GEMINI","model":"m","generatedAt":"2026-12-16T03:30:19.852810Z","content":{
          "summary":"S","valuation":"Fair.","risks":[{"title":"R"}],"peers":[{"name":"P"}],"segments":[{"name":"Cloud","percent":40}],
          "verdict":{"riskLevel":"LOW","researchFurther":["Debt"]},"news":[{"headline":"N"}],
          "sections":[{"title":"Business risks","text":"x"},{"title":"Earnings","text":"x"},{"title":"Products","text":"x"}]}}],
         "pending":[],"failures":[]}
        """
        let client = APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: StubTransport(json: body))
        let model = AnalysisViewModel(subject: .stock(StockRef(market: .us, symbol: "AAA", name: "Alpha")), service: AnalysisService(client: client))
        await model.load()
        #expect(model.sections.map(\.title) == ["Summary", "Verdict", "Revenue split", "Products", "Earnings", "Peers", "Valuation",
                                               "Risks", "Business risks", "News", "Research further"])
    }

    @Test func aSectionTheOrderDoesNotNameIsKept() {
        let sections = ["Extra", "Risks", "Summary"].map { ReportSection(title: $0, lines: []) }
        #expect(AnalysisReport.arrange(sections, by: AnalysisReport.stockOrder).map(\.title) == ["Summary", "Risks", "Extra"])
    }

    /// Every title a report gives is named in its order; a renamed section would otherwise slip to the end unnoticed.
    @Test func everySectionTitleInTheCodeHasAPlace() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/FolioKit/Analysis")
        let places = [AnalysisReport.stockOrder, AnalysisReport.sectorOrder, AnalysisReport.etfOrder, AnalysisReport.etfTypeOrder,
                      AnalysisReport.cryptoOrder, AnalysisReport.mutualFundOrder, AnalysisReport.ipoOrder].flatMap { $0 }
        let named = Set(places.compactMap { place in if case let .part(title) = place { title } else { nil } })
        for file in ["AnalysisReport", "SectorAnalysisReport", "StockAnalysisFigures", "EtfAnalysisReport", "CryptoAnalysisReport", "MutualFundAnalysisReport", "IpoAnalysisReport"] {
            let code = try String(contentsOf: folder.appending(path: file + ".swift"), encoding: .utf8)
            let used = Set(code.matches(of: /section\("([^"]+)"\)/).map { String($0.1) })
            #expect(used.subtracting(named).isEmpty, "\(file)")
        }
    }

    @Test func columnNamesAreReadWithTheFirstRowOnly() throws {
        let content = try json("""
        {"sections":[{"title":"Regions","columns":["Region","Share","Effect"],
                      "rows":[{"cells":["Asia","40%","Positive"]},{"cells":["Europe","25%","Weak"]},{"cells":["Africa","",""]}]},
                     {"title":"Other","columns":["Name","Share"],"rows":[{"cells":["A","1%"]}]}]}
        """)
        let spoken = AnalysisReport.narration(subject: "Alpha", sections: AnalysisReport.openSections(content, after: [])).map(\.text)
        #expect(spoken.dropFirst() == ["Regions.", "Asia. Share 40%, Effect Positive.", "Europe. 25%, Weak.", "Africa. not given, not given.",
                                       "Other.", "A. Share 1%."])
    }

    @Test func detailsAreNamedAgainOnlyWhenTheyChange() throws {
        let sections = AnalysisReport.stock(try json("""
        {"risks":[{"title":"A","level":"HIGH"},{"title":"B","level":"LOW"}],
         "peers":[{"name":"P","symbol":"PPP","peRatio":"20"},{"name":"Q","peRatio":"30"}]}
        """))
        let spoken = AnalysisReport.narration(subject: "Alpha", sections: sections).map(\.text)
        #expect(spoken.contains("A. Level High.") && spoken.contains("B. Low."))
        #expect(spoken.contains("P. Ticker PPP, P/E 20.") && spoken.contains("Q. P/E 30."), "a missing ticker must not shift the meaning")
    }
}

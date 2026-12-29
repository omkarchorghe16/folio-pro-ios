import Foundation
import Testing
@testable import FolioKit

struct ReportChartTests {
    private func json(_ text: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }

    @Test func aStockDrawsItsRatingsSharesAndReturnsInsteadOfTheirLines() throws {
        let sections = AnalysisReport.stock(try json("""
        {"verdict":{"attractiveness":"HIGH","riskLevel":"VERY_HIGH","reasoning":"Because."},
         "segments":[{"name":"Cloud","percent":60},{"name":"Devices","percent":40},{"name":"Unknown","percent":null}],
         "performance":{"returns":[{"period":"1 year","percent":12.5},{"period":"3 years","percent":-4}],
                        "risk":[{"label":"Beta","value":"1.2"}]}}
        """))
        let verdict = try #require(sections.first { $0.title == "Verdict" })
        #expect(verdict.chart?.kind == .gauges([RatingGauge(label: "Attractiveness", level: "High", filled: 3, steps: 3),
                                                RatingGauge(label: "Risk level", level: "Very high", filled: 4, steps: 4)]))
        #expect(verdict.lines.count == 3 && verdict.rows.map(\.text) == ["Because."], "still read aloud, not shown twice")
        let split = try #require(sections.first { $0.title == "Revenue split" })
        #expect(split.rows.isEmpty && split.chart?.spoken == "Cloud 60%, Devices 40%, Unknown not given")
        let price = try #require(sections.first { $0.title == "Share price" })
        #expect(price.chart?.kind == .bars([ChartPoint(label: "1 year", value: 12.5, display: "+12.5%"),
                                            ChartPoint(label: "3 years", value: -4, display: "-4%")], isChange: true))
        #expect(price.rows.map(\.title) == ["Beta"])
    }

    @Test func aSectorDrawsItsMarketAndKeepsTheLinesThatSayMore() throws {
        let sections = AnalysisReport.sector(try json("""
        {"marketSize":{"unit":"USD bn","points":[{"year":2026,"value":10},{"year":2027,"value":12,"forecast":true}]},
         "industries":[{"name":"Slow","growthPercent":-2,"description":"Shrinks."},{"name":"Fast","growthPercent":9},{"name":"Odd"}],
         "competition":{"countries":[{"country":"India","sharePercent":7,"strengths":"Skills"},{"country":"US","sharePercent":40}],
                        "costStructure":[{"item":"Labour","sharePercent":70},{"item":"Energy","sharePercent":30}],"pricingPower":"Weak."}}
        """))
        func section(_ title: String) throws -> ReportSection { try #require(sections.first { $0.title == title }) }
        #expect(try section("Market size").rows.isEmpty)
        #expect(try section("Market size").chart?.spoken == "2026 10 USD bn, 2027 (forecast) 12 USD bn")
        #expect(try section("Industries").chart?.spoken == "Fast +9%, Slow -2%" && section("Industries").rows.count == 3)
        #expect(try section("Global landscape").chart?.spoken == "US 40%, India 7%" && section("Global landscape").rows.count == 2)
        #expect(try section("Costs and pricing power").rows.map(\.text) == ["Weak."])
    }

    @Test func tooLittleOrUnknownDrawsNothing() throws {
        #expect(ReportChart.shares(try json(#"[{"name":"All","percent":100}]"#), name: "name", percent: "percent") == nil)
        #expect(ReportChart.verdict(try json(#"{"attractiveness":"HIGH","riskLevel":"ODD"}"#)) == nil)
        #expect(ReportChart.marketSize(try json(#"{"points":[{"year":2026,"value":1}]}"#)) == nil)
        #expect(ReportChart.changes(.null, name: "a", percent: "b") == nil)
    }

    @Test func theSeventhShareAndTheNextOnesHaveOneSlice() throws {
        let values = JSONValue.array((1...9).map { .object(["name": .string("P\($0)"), "percent": .number(Double($0))]) })
        guard case let .shares(parts)? = ReportChart.shares(values, name: "name", percent: "percent") else { Issue.record("no chart"); return }
        #expect(parts.map(\.slot) == [0, 1, 2, 3, 4, 5, 6, 6, 6])
    }

    @Test func calendarYearsAreWrittenWithoutAComma() throws {
        let chart = ReportChart.changes(try json(#"[{"year":2024,"percent":3},{"year":2025,"percent":4}]"#), name: "year", percent: "percent")
        #expect(chart?.names == ["2024", "2025"])
    }

    /// The same rules as the web app's `column-bars.spec.ts`.
    @Test func aTableColumnIsDrawnOnlyWhenEveryCellIsTheSameKindOfAmount() {
        func column(_ cells: [String]) -> [Double]? { ColumnFigures.first(of: cells.map { ["Name", $0] })?.points.map(\.value) }
        #expect(column(["$1,200", "~$800", "—"]) == [1200, 800])
        #expect(column(["12%", "-3%"]) == [12, -3])
        #expect(column(["$12", "₹8"]) == nil, "two currencies")
        #expect(column(["10-12%", "8%"]) == nil, "a range")
        #expect(column(["2025", "2026"]) == nil, "years")
        #expect(column(["Strong", "8%"]) == nil && column(["8%"]) == nil && column(["0", "0"]) == nil)
        #expect(ColumnFigures.first(of: [["A", "Good", "5"], ["B", "Bad", "6"]])?.column == 2)
    }

    @Test func anOpenTableOfNamesAndAmountsBecomesItsChart() throws {
        let sections = AnalysisReport.openSections(try json("""
        {"sections":[{"title":"Products","columns":["Product","Revenue"],"rows":[{"cells":["A","$5 billion"]},{"cells":["B","$3 billion"]}]},
                     {"title":"Regions","columns":["Region","Share","Effect"],"rows":[{"cells":["Asia","40%","Tailwind"]},{"cells":["Europe","25%","Weak"]}]}]}
        """), after: [])
        #expect(sections[0].chart?.title == "Revenue" && sections[0].rows.isEmpty && sections[0].lines.count == 2)
        #expect(sections[1].chart?.title == "Share" && sections[1].rows.count == 2)
    }
}

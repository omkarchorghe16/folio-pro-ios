import Foundation
import Testing
@testable import FolioKit

struct AnalysisToneTests {
    private func json(_ text: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }

    @Test func wordsAndTitlesHaveTheColoursOfTheWeb() {
        #expect(["Tailwind", " STRONG ", "Mixed", "weak", "High"].map(AnalysisTone.of(word:)) == [.good, .good, .mid, .bad, nil])
        #expect(["Key strengths", "Weaknesses", "Red flags", "Strengths and weaknesses", "Peers"].map(AnalysisTone.of(title:))
                == [.good, .bad, .bad, nil, nil])
    }

    @Test func effectsAreColouredChipsAndSwotLinesGoByTheirOwnName() throws {
        let driver = AnalysisReport.stock(try json(#"{"drivers":[{"title":"Rates","effect":"HEADWIND","impact":"HIGH"}]}"#))[0]
        #expect(driver.lines[0].facts.map(\.tone) == [.bad, nil])
        let swot = AnalysisReport.sector(try json(#"{"swot":{"strengths":["A"],"weaknesses":["B"],"threats":["C"]}}"#))[0]
        #expect(swot.lines.map(swot.tone(of:)) == [.good, .bad, nil])
        let open = AnalysisReport.openSections(try json("""
        {"sections":[{"title":"Raw materials","columns":["Material","Effect","Share"],"rows":[{"cells":["Steel","Negative","40%"]}]}]}
        """), after: [])[0]
        #expect(open.lines[0].text == "Share: 40%" && open.lines[0].facts == [ReportFact(label: "Effect", value: "Negative")])
    }

    @Test func peersFundamentalsAndTheOrderBookAreShown() throws {
        let content = try json("""
        {"peers":[{"name":"Beta","symbol":"BBB","scale":"SMALL","peRatio":"Loss-making","niche":"Trust services"}],
         "fundamentals":{"asOf":"FY26","assessment":"Sound.","groups":[{"name":"Growth","rating":"STRONG",
           "metrics":[{"label":"Sales","value":"12%","note":"3 years"},{"label":"Long","value":"A value that is much too long for one small chip","note":null},{"label":"None","value":""}]}]},
         "orderBook":{"amount":125000.5,"asOf":"Sep 2026","history":[{"period":"FY25","amount":90000},{"period":"FY24","amount":null}],
           "yearsOfRevenue":2.5,"percentOfMarketValue":40,"note":"Mostly defence."}}
        """)
        let sections = AnalysisReport.stock(content, market: .india)
        #expect(sections.map(\.title) == ["Order book", "Fundamentals", "Peers"])
        let growth = sections[1].lines[0]
        #expect(growth.facts.map(\.display) == ["Strong", "Sales: 12%"] && growth.facts[0].tone == .good)
        #expect(growth.text.contains("Sales: 3 years") && growth.text.contains("Long: A value"))
        #expect(sections[0].lines.map(\.title) == ["₹1,25,000.5 Cr", "FY25", nil])
        #expect(sections[0].lines[0].facts.map(\.display) == ["As of: Sep 2026", "Years of revenue: 2.5", "Of the market value: 40%"])
        #expect(sections[2].lines[0].facts.map(\.display) == ["Ticker: BBB", "Size: Small", "P/E: Loss-making", "Niche: Trust services"])
        #expect(AnalysisReport.stock(content, market: .us)[0].lines[0].title == "US$125,000.5 billion")
    }

    @Test func aRatingIsColouredByWhatItRates() {
        func tones(_ label: String) -> [AnalysisTone?] { ["Low", "Medium", "High", "Very high", "Other"].map { AnalysisTone.of(rating: $0, named: label) } }
        #expect(tones("Risk level") == [.good, .mid, .caution, .bad, nil])
        #expect(tones("Opportunity") == [.caution, .mid, .good, .good, nil])
        #expect(tones("Market cap").allSatisfy { $0 == nil })
        #expect(AnalysisTone.of(rating: "Expensive", named: "Valuation") == .caution)
    }

    @Test func aLineOfANeutralSectionTakesTheColourOfItsRating() {
        let risk = ReportLine(id: 0, title: "Rates", text: "", symbol: nil, facts: [ReportFact(label: "Level", value: "High")])
        let driver = ReportLine(id: 1, title: "Demand", text: "", symbol: nil, facts: [ReportFact(label: "Effect", value: "Tailwind")])
        let plain = ReportLine(id: 2, title: "Founded", text: "1999", symbol: nil)
        let section = ReportSection(title: "Notes", lines: [risk, driver, plain])
        #expect(section.lines.map(section.tone(of:)) == [.caution, .good, nil])
    }
}

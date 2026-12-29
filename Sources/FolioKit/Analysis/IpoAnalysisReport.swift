import Foundation

extension AnalysisReport {
    public static func ipo(_ content: JSONValue) -> [ReportSection] {
        var report = Builder()
        report.line(nil, content["summary"].text)
        report.section("Summary")
        report.line(nil, content["businessModel"].text)
        report.section("The business")
        report.line("Risk level", content["verdict"]["riskLevel"].word, ifKnown: true)
        report.line("Suited for", content["verdict"]["suitedFor"].text, ifKnown: true)
        report.line(nil, content["verdict"]["reasoning"].text)
        report.section("Verdict")
        report.points(content["highlights"], "label", ["value", "note"])
        report.section("Highlights")
        report.points(content["useOfProceeds"], "purpose", ["sharePercent", "detail"])
        report.section("Use of the money")
        report.points(content["strengths"], "title", ["detail"])
        report.section("Strengths")
        report.points(content["risks"], "title", ["level", "detail"])
        report.section("Risks")
        report.texts(content["redFlags"])
        report.section("Red flags")
        report.points(content["peers"], "name", ["symbol", "comparison"], symbolKey: "symbol")
        report.section("Peers")
        report.line(content["valuation"]["assessment"].word, content["valuation"]["reasoning"].text)
        report.section("Valuation")
        report.texts(content["checklist"])
        report.section("Check before applying")
        report.line(nil, content["notes"].text)
        report.section("Notes")
        return arrange(report.sections, by: ipoOrder)
    }
}

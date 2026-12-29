import Foundation

extension AnalysisReport {
    /// A category or a fund. The names are funds, so no line opens a stock.
    public static func mutualFund(_ content: JSONValue) -> [ReportSection] {
        var report = Builder()
        report.line(nil, content["summary"].text)
        report.section("Summary")
        report.line(nil, content["whatItIs"].text)
        report.section("What it is")
        report.verdict(content["verdict"], [("Attractiveness", "attractiveness"), ("Risk level", "riskLevel"),
                                            ("Cost", "cost"), ("Opportunity", "opportunity")])
        report.points(content["keyFacts"], "label", ["value", "note"])
        report.section("Key facts")
        report.points(content["funds"], "name", ["amc", "note"])
        report.section("Funds to know")
        report.line(nil, content["portfolio"].text)
        report.section("Portfolio")
        report.line(nil, content["performance"]["summary"].text)
        report.points(content["performance"]["risk"], "label", ["value", "note"])
        report.section("Performance")
        report.points(content["drivers"], "title", ["effect", "impact", "detail"])
        report.section("What moves it")
        report.points(content["risks"], "title", ["level", "detail"])
        report.section("Risks")
        report.points(content["alternatives"], "name", ["amc", "note"])
        report.section("Alternatives")
        report.line(nil, content["suitability"].text)
        report.section("Who it suits")
        report.line(nil, content["taxation"].text)
        report.section("Tax")
        report.line(nil, content["notes"].text)
        report.section("Notes")
        return arrange(report.sections, by: mutualFundOrder)
    }
}

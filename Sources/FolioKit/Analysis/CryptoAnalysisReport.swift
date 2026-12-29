import Foundation

extension AnalysisReport {
    /// A coin or a group. Its tickers are coins, so no line opens a stock.
    public static func crypto(_ content: JSONValue) -> [ReportSection] {
        var report = Builder()
        report.line(nil, content["summary"].text)
        report.section("Summary")
        report.line(nil, content["whatItIs"].text)
        report.section("What it is")
        report.texts(content["useCases"])
        report.section("Uses")
        report.verdict(content["verdict"], [("Attractiveness", "attractiveness"), ("Risk level", "riskLevel"),
                                            ("Maturity", "maturity"), ("Opportunity", "opportunity")])
        report.points(content["stats"], "label", ["value", "note"])
        report.section("Figures")
        report.points(content["technology"], "title", ["detail"])
        report.section("Technology")
        report.line(nil, content["tokenomics"]["summary"].text)
        report.points(content["tokenomics"]["metrics"], "label", ["value", "note"])
        report.section("Tokenomics")
        report.points(content["coins"], "name", ["symbol", "note"])
        report.section("Coins to know")
        report.points(content["performance"]["returns"], "period", ["percent"])
        report.points(content["performance"]["risk"], "label", ["value", "note"])
        report.line(nil, content["performance"]["notes"].text)
        report.section("Performance")
        report.points(content["drivers"], "title", ["effect", "impact", "detail"])
        report.section("What moves it")
        report.points(content["risks"], "title", ["level", "detail"])
        report.section("Risks")
        report.points(content["competitors"], "name", ["symbol", "comparison"])
        report.section("Competitors")
        report.points(content["developments"], "title", ["period", "detail"])
        report.section("Developments")
        report.line(nil, content["regulation"].text)
        report.section("Regulation")
        report.line(nil, content["security"].text)
        report.section("Security")
        report.line(nil, content["notes"].text)
        report.section("Notes")
        return arrange(report.sections, by: cryptoOrder)
    }
}

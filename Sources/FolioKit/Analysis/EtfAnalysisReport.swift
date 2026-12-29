import Foundation

/// The sections of an analysis of one ETF and of an ETF type.
extension AnalysisReport {
    public static func etf(_ content: JSONValue) -> [ReportSection] {
        var report = Builder()
        report.line(nil, content["summary"].text)
        report.section("Summary")
        report.line(nil, content["objective"].text)
        report.section("Objective")
        report.verdict(content["verdict"], [("Attractiveness", "attractiveness"), ("Risk level", "riskLevel"),
                                            ("Cost", "cost"), ("Opportunity", "opportunity")])
        report.points(content["keyFacts"], "label", ["value", "note"])
        report.section("Key facts")
        report.points(content["holdings"], "name", ["symbol", "weightPercent"], symbolKey: "symbol")
        report.section("Holdings")
        report.points(content["sectors"], "name", ["percent"])
        report.chart(ReportChart.shares(content["sectors"], name: "name", percent: "percent"))
        report.section("Sectors")
        report.points(content["performance"]["returns"], "period", ["percent"])
        report.chart(ReportChart.changes(content["performance"]["returns"], name: "period", percent: "percent"))
        report.points(content["performance"]["risk"], "label", ["value", "note"])
        report.line(nil, content["performance"]["notes"].text)
        report.section("Performance")
        report.points(content["drivers"], "title", ["effect", "impact", "detail"])
        report.section("What moves it")
        report.points(content["risks"], "title", ["level", "detail"])
        report.section("Risks")
        report.points(content["alternatives"], "name", ["symbol", "comparison"], symbolKey: "symbol")
        report.section("Alternatives")
        report.line(nil, content["suitability"].text)
        report.section("Who it suits")
        report.line(nil, content["taxation"].text)
        report.section("Tax")
        report.points(content["stocks"], "name", ["symbol", "marketCap", "peRatio", "weightPercent"], symbolKey: "symbol")
        report.section("All stocks")
        report.line(nil, content["notes"].text)
        report.section("Notes")
        return arrange(report.sections, by: etfOrder)
    }

    public static func etfType(_ content: JSONValue) -> [ReportSection] {
        var report = Builder()
        report.line(nil, content["summary"].text)
        report.section("Summary")
        report.texts(content["usedFor"])
        report.section("Used for")
        report.line(nil, content["boundaries"].text)
        report.line(nil, content["structure"].text)
        report.section("What counts")
        report.points(content["howItWorks"], "title", ["detail"])
        report.section("How it works")
        report.verdict(content["verdict"], [("Attractiveness", "attractiveness"), ("Risk level", "riskLevel"),
                                            ("Diversification", "diversification"), ("Product quality", "productQuality"),
                                            ("Opportunity", "opportunity")])
        report.points(content["categoryStats"], "label", ["value", "note"])
        report.section("Category figures")
        report.points(content["composition"], "name", ["sharePercent", "note"])
        report.chart(ReportChart.shares(content["composition"], name: "name", percent: "sharePercent"))
        report.section("Composition")
        report.points(content["topHoldings"], "name", ["symbol", "weightPercent", "note"], symbolKey: "symbol")
        report.section("Top holdings")
        report.points(content["indices"], "name", ["provider", "constituents", "weighting", "note"])
        report.section("Indices")
        report.points(content["countries"], "name", ["sharePercent", "note"])
        report.chart(ReportChart.shares(content["countries"], name: "name", percent: "sharePercent"))
        report.section("Countries")
        report.points(content["issuers"], "name", ["sharePercent", "note"])
        report.chart(ReportChart.shares(content["issuers"], name: "name", percent: "sharePercent"))
        report.section("Issuers")
        report.points(content["developments"], "title", ["period", "detail"])
        report.section("Developments")
        for year in content["calendarYears"].list {
            if let number = year["year"].number, let percent = year["percent"].text { report.line("\(Int(number))", "\(percent)%") }
        }
        report.chart(ReportChart.changes(content["calendarYears"], name: "year", percent: "percent"))
        for item in content["performance"]["returns"].list {
            let parts = [item["categoryPercent"].text.map { "Category \($0)%" },
                         item["benchmarkPercent"].text.map { "Benchmark \($0)%" }].compactMap { $0 }
            report.line(item["period"].text, parts.isEmpty ? nil : parts.joined(separator: " · "))
        }
        report.points(content["performance"]["risk"], "label", ["value", "note"])
        report.line(nil, content["performance"]["notes"].text)
        report.section("Performance")
        report.line(content["lifeCycle"]["stage"].word, content["lifeCycle"]["reasoning"].text)
        report.section("Life cycle")
        report.points(content["drivers"], "title", ["effect", "impact", "detail"])
        report.section("What moves it")
        let costs = content["costs"]
        for (title, key) in [("Expense ratio", "expenseRatio"), ("Tracking", "tracking"), ("Liquidity", "liquidity")] {
            if let value = costs[key].text { report.line(title, value) }
        }
        report.texts(costs["hiddenCosts"])
        report.section("Costs")
        report.line(nil, content["tax"]["summary"].text)
        report.line(nil, content["tax"]["crossBorder"].text)
        report.section("Tax")
        report.line(content["valuation"]["assessment"].word, content["valuation"]["reasoning"].text)
        report.points(content["valuation"]["metrics"], "label", ["value", "note"])
        report.section("Valuation")
        report.points(content["comparisons"], "name", ["comparison"])
        report.section("Compared with")
        report.line(nil, content["portfolioRole"].text)
        report.section("Role in a portfolio")
        report.points(content["risks"], "title", ["level", "detail"])
        report.section("Risks")
        report.points(content["etfs"], "name", ["symbol", "issuer", "expenseRatio", "aum", "note"], symbolKey: "symbol")
        report.section("ETFs")
        report.points(content["bestEtfs"], "name", ["symbol", "reason"], symbolKey: "symbol")
        report.section("Stronger ETFs")
        report.points(content["worstEtfs"], "name", ["symbol", "reason"], symbolKey: "symbol")
        report.section("Weaker ETFs")
        report.points(content["fundAlternatives"], "name", ["provider", "note"])
        report.section("Fund alternatives")
        report.points(content["stocks"], "name", ["symbol", "marketCap", "peRatio", "weightPercent"], symbolKey: "symbol")
        report.section("All stocks")
        report.texts(content["sources"])
        report.section("Sources")
        report.line(nil, content["notes"].text)
        report.section("Notes")
        return arrange(report.sections, by: etfTypeOrder)
    }
}

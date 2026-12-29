import Foundation

/// The sections of a sector analysis.
extension AnalysisReport {
    public static func sector(_ content: JSONValue) -> [ReportSection] {
        var report = Builder()
        report.line(nil, content["summary"].text)
        report.section("Overview")
        report.line(nil, content["businessModel"].text)
        report.section("How it makes money")
        report.points(content["keyMetrics"], "label", ["value", "note"])
        report.section("Key figures")
        let unit = content["marketSize"]["unit"].text ?? ""
        for point in content["marketSize"]["points"].list {
            guard let year = point["year"].number, let value = point["value"].text else { continue }
            report.line("\(Int(year))\(point["forecast"] == .bool(true) ? " (forecast)" : "")", "\(value) \(unit)")
        }
        report.chart(ReportChart.marketSize(content["marketSize"]))
        report.section("Market size")
        report.points(content["segments"], "name", ["sharePercent"])
        report.chart(ReportChart.shares(content["segments"], name: "name", percent: "sharePercent"))
        report.section("Segments")
        report.points(content["industries"], "name", ["outlook", "growthPercent", "description"])
        report.chart(ReportChart.changes(content["industries"], name: "name", percent: "growthPercent", fastestFirst: true), title: "Growth a year")
        report.section("Industries")
        for stage in content["valueChain"].list {
            let players = stage["players"].list.compactMap(\.text).joined(separator: ", ")
            report.line(stage["stage"].text, [stage["description"].text, players.isEmpty ? nil : players]
                .compactMap { $0 }.joined(separator: " · "))
        }
        report.section("Value chain")
        report.points(content["companies"], "name", ["symbol", "role"], symbolKey: "symbol")
        report.section("Leading companies")
        report.points(content["stocks"], "name", ["symbol", "marketCap", "peRatio", "weightPercent"], symbolKey: "symbol")
        report.section("All stocks")
        report.points(content["growthDrivers"], "title", ["detail"])
        report.section("Growth drivers")
        report.points(content["risks"], "title", ["detail"])
        report.section("Risks")
        for (title, key) in [("Strengths", "strengths"), ("Weaknesses", "weaknesses"), ("Opportunities", "opportunities"),
                             ("Threats", "threats")] {
            let items = content["swot"][key].list.compactMap(\.text)
            if !items.isEmpty { report.line(title, items.joined(separator: "; ")) }
        }
        report.section("SWOT")
        report.points(content["developments"], "title", ["period", "detail"])
        report.section("Policy and developments")

        let competition = content["competition"]
        report.points(competition["countries"], "country", ["sharePercent", "strengths", "tradePosition"])
        report.chart(ReportChart.countryShares(competition["countries"]), title: "Share of the world")
        report.line(nil, competition["globalComparison"].text)
        report.line(nil, competition["concentration"].text)
        report.section("Global landscape")
        report.points(competition["resourceControl"], "resource", ["controlledBy", "note"])
        report.section("Who controls key materials")
        report.points(competition["fiveForces"], "force", ["rating", "reason"])
        report.section("Five forces")
        report.points(competition["competitors"], "name", ["symbol", "position", "marketSharePercent", "advantage", "positive", "negative"],
                      symbolKey: "symbol")
        report.section("Competitive positions")
        report.points(competition["profitability"], "metric", ["typicalRange", "note"])
        report.section("Typical profitability")
        report.points(competition["costStructure"], "item", ["sharePercent"])
        report.chart(ReportChart.shares(competition["costStructure"], name: "item", percent: "sharePercent"))
        report.line(nil, competition["pricingPower"].text)
        report.section("Costs and pricing power")

        let outlook = content["outlook"]
        report.line(outlook["lifeCycle"]["stage"].word, outlook["lifeCycle"]["reason"].text)
        report.line(outlook["cyclePosition"]["position"].word, outlook["cyclePosition"]["reason"].text)
        report.section("Cycle")
        report.points(outlook["demandDrivers"], "driver", ["direction", "impact", "detail"])
        report.section("Demand drivers")
        report.points(outlook["regulation"], "topic", ["effect", "detail"])
        let regulators = outlook["regulators"].list.compactMap(\.text)
        if !regulators.isEmpty { report.line("Regulators", regulators.joined(separator: ", ")) }
        report.section("Regulation")
        report.points(outlook["opportunities"], "title", ["bucket", "detail"])
        report.section("Opportunities")
        report.points(outlook["riskMap"], "risk", ["level", "detail"])
        report.section("Risk map")
        let verdict = outlook["verdict"]
        for (title, key) in [("Attractiveness", "attractiveness"), ("Competitive intensity", "competitiveIntensity"),
                             ("Long-term opportunity", "longTermOpportunity")] {
            if let value = verdict[key].word { report.line(title, value) }
        }
        for (title, key) in [("Biggest driver", "biggestDriver"), ("Biggest risk", "biggestRisk")] {
            if let value = verdict[key].text { report.line(title, value) }
        }
        report.line(nil, verdict["reasoning"].text)
        report.section("Verdict")
        return arrange(report.sections, by: sectorOrder)
    }
}

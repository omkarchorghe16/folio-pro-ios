import Foundation

/// One paragraph of an analysis: what is shown, what is read aloud and the stock it can open.
public struct ReportLine: Equatable, Identifiable, Sendable {
    public let id: Int
    public let title: String?
    public let text: String
    public let symbol: String?

    public var spoken: String {
        [title, text.isEmpty ? nil : text].compactMap { $0 }
            .map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }.joined(separator: ". ") + "."
    }
}

public struct ReportSection: Equatable, Identifiable, Sendable {
    public let title: String
    public let lines: [ReportLine]
    public var id: String { title }
}

/// Turns the saved content of a stock or sector analysis into sections; empty parts are left out.
public enum AnalysisReport {
    struct Builder {
        var sections: [ReportSection] = []
        private var lines: [ReportLine] = []
        private var count = 0

        mutating func line(_ title: String?, _ text: String?, symbol: String? = nil) {
            guard title != nil || text != nil else { return }
            lines.append(ReportLine(id: count, title: title, text: text ?? "", symbol: symbol))
            count += 1
        }

        /// A rating that is left out when the provider did not give it.
        mutating func line(_ title: String, _ text: String?, ifKnown: Bool) {
            if text != nil { line(title, text) }
        }

        /// Closes the section made of the lines added since the last one.
        mutating func section(_ title: String) {
            if !lines.isEmpty { sections.append(ReportSection(title: title, lines: lines)) }
            lines = []
        }

        mutating func verdict(_ verdict: JSONValue, _ ratings: [(String, String)]) {
            for (title, key) in ratings {
                if let value = verdict[key].word { line(title, value) }
            }
            line(nil, verdict["reasoning"].text)
            section("Verdict")
            texts(verdict["researchFurther"])
            section("Research further")
            texts(verdict["avoid"])
            section("Avoid")
        }

        /// Title and detail pairs, such as risks or key facts.
        mutating func points(_ values: JSONValue, _ titleKey: String, _ details: [String], symbolKey: String? = nil) {
            for value in values.list {
                let detail = details.compactMap { key -> String? in
                    if key.hasSuffix("Percent") || key == "percent" { return value[key].text.map { "\($0)%" } }
                    return ["level", "effect", "impact", "position", "outlook", "rating", "direction", "bucket"].contains(key) ? value[key].word : value[key].text
                }
                line(titleKey == "force" ? value[titleKey].word : value[titleKey].text, detail.isEmpty ? nil : detail.joined(separator: " · "),
                     symbol: symbolKey.flatMap { ticker(value[$0].text) })
            }
        }

        mutating func texts(_ values: JSONValue) {
            for value in values.list { line(nil, value.text) }
        }
    }

    /// "NYSE:LMT" or "INFY.NS" as the plain ticker.
    static func ticker(_ text: String?) -> String? {
        guard var symbol = text?.split(separator: ":").last.map(String.init)?.trimmingCharacters(in: .whitespaces).uppercased()
        else { return nil }
        if symbol.hasSuffix(".NS") || symbol.hasSuffix(".BO") { symbol.removeLast(3) }
        return symbol.isEmpty || symbol.contains(" ") ? nil : symbol
    }

    public static func stock(_ content: JSONValue) -> [ReportSection] {
        var report = Builder()
        report.line(nil, content["summary"].text)
        report.section("Summary")
        report.line(nil, content["business"].text)
        report.section("The business")
        let verdict = content["verdict"]
        for (title, key) in [("Attractiveness", "attractiveness"), ("Risk level", "riskLevel"), ("Valuation", "valuation"),
                             ("Opportunity", "opportunity")] {
            if let value = verdict[key].word { report.line(title, value) }
        }
        report.line(nil, verdict["reasoning"].text)
        report.section("Verdict")
        report.texts(verdict["researchFurther"])
        report.section("Research further")
        report.texts(verdict["watch"])
        report.section("Watch")
        report.points(content["keyFacts"], "label", ["value", "note"])
        report.section("Key facts")
        report.points(content["segments"], "name", ["percent"])
        report.section("Revenue split")
        report.points(content["performance"]["returns"], "period", ["percent"])
        report.points(content["performance"]["risk"], "label", ["value", "note"])
        report.line(nil, content["performance"]["notes"].text)
        report.section("Share price")
        report.texts(content["strengths"])
        report.section("Strengths")
        report.texts(content["weaknesses"])
        report.section("Weaknesses")
        report.points(content["drivers"], "title", ["effect", "impact", "detail"])
        report.section("What moves it")
        report.points(content["risks"], "title", ["level", "detail"])
        report.section("Risks")
        report.points(content["peers"], "name", ["symbol", "comparison"], symbolKey: "symbol")
        report.section("Peers")
        report.line(nil, content["valuation"].text)
        report.section("Valuation")
        report.line(nil, content["outlook"].text)
        report.section("Outlook")
        report.line(nil, content["notes"].text)
        report.section("Notes")
        return report.sections
    }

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
        report.section("Market size")
        report.points(content["segments"], "name", ["sharePercent"])
        report.section("Segments")
        report.points(content["industries"], "name", ["outlook", "growthPercent", "description"])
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
        return report.sections
    }

    /// The text to read aloud in order, in pieces that pause and resume cleanly.
    public static func narration(subject: String, sections: [ReportSection]) -> [(lineID: Int?, text: String)] {
        [(nil, "\(subject) analysis. These are AI-generated estimates and can be wrong.")]
            + sections.flatMap { section in
                [(section.lines.first?.id, "\(section.title).")] + section.lines.map { (Optional($0.id), $0.spoken) }
            }
    }
}

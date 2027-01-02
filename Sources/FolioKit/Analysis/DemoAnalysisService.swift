import Foundation

/// A made-up analysis with a little of everything, so that each kind of row and chart can be seen without a backend.
public struct DemoAnalysisService: AnalysisServicing {
    public init() {}

    private static let content = """
    {"summary":"A made-up analysis for demos.",
     "companies":[{"name":"Gamma Ltd","symbol":"NASDAQ:CCC","role":"Example company"}],
     "peers":[{"name":"Gamma Ltd","symbol":"CCC"}],
     "risks":[{"title":"Demo risk","level":"LOW","detail":"Made-up text that explains the risk in a sentence or two, so the layout can be checked."}],
     "keyMetrics":[{"label":"Typical margin","value":"18%","note":"An example figure, not real data."}],
     "industries":[{"name":"Example industry","outlook":"POSITIVE","growthPercent":12,"description":"What this part of the sector does, in plain words."},
                   {"name":"Second industry","outlook":"WEAK","growthPercent":-3,"description":"Another made-up part."}],
     "verdict":{"attractiveness":"HIGH","riskLevel":"MEDIUM","valuation":"FAIR","opportunity":"HIGH"},
     "segments":[{"name":"Cloud","percent":45,"sharePercent":45},{"name":"Devices","percent":30,"sharePercent":30},
                 {"name":"Services","percent":15,"sharePercent":15},{"name":"Other","percent":10,"sharePercent":10}],
     "performance":{"returns":[{"period":"1 month","percent":2.5},{"period":"1 year","percent":18},{"period":"3 years","percent":-6}]},
     "marketSize":{"unit":"USD bn","points":[{"year":2025,"value":80},{"year":2026,"value":95},{"year":2027,"value":112,"forecast":true}]},
     "sections":[{"title":"Products","columns":["Product","Revenue"],"rows":[{"cells":["Example suite","$12 billion"]},{"cells":["Example phone","$7 billion"]}]}]}
    """

    private func state(_ subject: AnalysisSubject, generatedAt: Date = Date(timeIntervalSince1970: 1_790_000_000)) -> AnalysisState {
        guard case var .object(fields)? = try? JSONDecoder().decode(JSONValue.self, from: Data(Self.content.utf8)) else { return AnalysisState() }
        let name = if case let .stock(stock) = subject { stock.symbol } else { subject.title }
        let news = [(0, "A made-up headline about \(name) that is long enough to need a second line on the phone"), (1, "Another example headline for \(name)")]
        fields["news"] = .array(news.map { daysAgo, headline in
            .object(["headline": .string(headline), "publisher": .string("Demo Times"),
                     "date": .string(NewsDay.key(of: Date().addingTimeInterval(Double(-daysAgo) * 86_400)))])
        })
        return AnalysisState(analyses: [SavedAnalysis(provider: "GEMINI", model: "demo", generatedAt: generatedAt,
                                                      content: .object(fields))])
    }

    public func saved(_ subject: AnalysisSubject) async throws -> AnalysisState {
        // Two without an analysis, so that this state can be seen too.
        ["Gold", "Agriculture & Fertilizers"].contains(subject.title) ? AnalysisState() : state(subject)
    }
    public func generate(_ subject: AnalysisSubject) async throws -> AnalysisState { state(subject, generatedAt: Date()) }
}

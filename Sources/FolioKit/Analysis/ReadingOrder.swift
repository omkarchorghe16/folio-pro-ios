import Foundation

/// The order every AI analysis is shown and read in: what it is and the verdict, how it earns, whether the numbers are healthy, how it
/// compares, whether the price is fair, what can lift it, what can go wrong, then news and what to check next. The web app has the same
/// order (`reading-stage.ts` and the analysis templates); change both together.
enum ReadingStage {
    case business, numbers, position, price, growth, risk, more

    /// The first match wins, so "Business risks" is about risk and "Returns vs peers" about the numbers.
    private static let words: [(ReadingStage, String)] = [
        (.risk, "risks?|wrong|fails?|red flags?|threats?|headwinds?"),
        (.price, "valuation|valued|fair value|share price|price targets?|multiples"),
        (.numbers, "earnings|profitability|margins?|returns?|balance sheet|cash flows?|financials?|fundamentals?|scorecard|debt|"
            + "dividends?|management|ownership|shareholding|capital allocation|costs?"),
        (.position, "competitors?|competition|competitive|moat|peers?|swot|strengths?|weakness(es)?|market share"),
        (.growth, "growth|opportunit(y|ies)|catalysts?|outlook|future|drivers?|tailwinds?|scenarios?|forecasts?|guidance|estimates?"),
        (.business, "at a glance|products?|services?|business|industry|value chain|inputs?|suppl(y|iers?)|raw materials?|revenue|"
            + "segments?|customers?|clients?|partners?|partnerships?|alliances?|order book|technology|composition"),
    ]

    /// Where a part that the prompt named belongs, from the words of its title.
    static func of(title: String) -> ReadingStage {
        words.first { title.range(of: "\\b(\($0.1))\\b", options: [.regularExpression, .caseInsensitive]) != nil }?.0 ?? .more
    }
}

extension AnalysisReport {
    enum Place {
        /// A fixed section, by its title.
        case part(String)
        /// The parts of the prompt that belong to this stage.
        case open(ReadingStage)
    }

    /// The sections in reading order. One that the order does not name comes last, so nothing is ever lost.
    static func arrange(_ fixed: [ReportSection], open: [ReportSection] = [], by order: [Place]) -> [ReportSection] {
        var rest = fixed
        var result: [ReportSection] = []
        for place in order {
            switch place {
            case let .part(title):
                if let index = rest.firstIndex(where: { $0.title == title }) { result.append(rest.remove(at: index)) }
            case let .open(stage):
                result += open.filter { ReadingStage.of(title: $0.title) == stage }
            }
        }
        return result + rest
    }

    private static func parts(_ titles: String...) -> [Place] { titles.map(Place.part) }
    /// Not a chain of `+`: the older Swift compiler of the pipeline takes too long to type-check one.
    private static func joined(_ groups: [Place]...) -> [Place] { groups.flatMap { $0 } }

    static let stockOrder: [Place] = joined(
        parts("Summary", "The business", "Verdict", "Key facts", "Revenue split", "Order book"),
        [.open(.business)], parts("Fundamentals"), [.open(.numbers)],
        parts("Strengths", "Weaknesses", "Peers"), [.open(.position)],
        parts("Valuation", "Share price"), [.open(.price)],
        parts("What moves it", "Outlook"), [.open(.growth)],
        parts("Risks"), [.open(.risk), .open(.more)], parts("Research further", "Watch", "Notes"))

    static let sectorOrder: [Place] = joined(
        parts("Overview", "How it makes money", "Verdict", "Key figures", "Market size", "Segments",
              "Industries", "Value chain"),
        [.open(.business), .open(.numbers)],
        parts("Leading companies", "Global landscape", "Who controls key materials", "Five forces", "Competitive positions",
              "Typical profitability", "Costs and pricing power", "SWOT"),
        [.open(.position), .open(.price)],
        parts("Cycle", "Demand drivers", "Regulation", "Opportunities", "Risk map"), [.open(.growth)],
        parts("Growth drivers", "Risks"), [.open(.risk)],
        parts("Policy and developments"), [.open(.more)], parts("All stocks"))

    static let etfOrder: [Place] = joined(
        parts("Summary", "Objective", "Verdict", "Key facts", "Holdings", "Sectors"), [.open(.business), .open(.numbers)],
        parts("Alternatives"), [.open(.position)], parts("Performance"), [.open(.price)],
        parts("What moves it"), [.open(.growth)], parts("Risks"), [.open(.risk)],
        parts("Who it suits", "Tax"), [.open(.more)], parts("Research further", "Avoid", "All stocks", "Notes"))

    static let etfTypeOrder: [Place] = parts(
        "Summary", "Used for", "What counts", "Verdict", "Category figures", "How it works", "Composition", "Top holdings", "Countries", "Indices",
        "Costs", "ETFs", "Stronger ETFs", "Weaker ETFs", "Issuers", "Role in a portfolio", "Compared with", "Fund alternatives",
        "Valuation", "Performance", "What moves it", "Life cycle", "Risks", "Tax", "Developments",
        "Research further", "Avoid", "Sources", "All stocks", "Notes")

    static let cryptoOrder: [Place] = parts(
        "Summary", "What it is", "Uses", "Verdict", "Figures", "Technology", "Coins to know", "Tokenomics", "Competitors", "Performance",
        "What moves it", "Risks", "Regulation", "Security", "Developments", "Research further", "Avoid", "Notes")

    static let mutualFundOrder: [Place] = parts(
        "Summary", "What it is", "Portfolio", "Verdict", "Key facts", "Funds to know", "Alternatives", "Performance", "What moves it", "Risks",
        "Who it suits", "Tax", "Research further", "Avoid", "Notes")

    static let ipoOrder: [Place] = parts(
        "Summary", "The business", "Verdict", "Highlights", "Use of the money", "Strengths", "Valuation", "Peers", "Risks", "Red flags",
        "Check before applying", "Notes")
}

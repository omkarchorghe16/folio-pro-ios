import Foundation

/// The colour of a finding: green, yellow, orange or red. The word beside it always says the same. The rules are those of the web
/// app's `analysis-tone.ts` and of its level badges (`_sectors.scss`); change both.
public enum AnalysisTone: Equatable, Sendable {
    case good, mid, caution, bad

    private static let words: [String: AnalysisTone] = [
        "tailwind": .good, "positive": .good, "strong": .good, "strength": .good,
        "neutral": .mid, "mixed": .mid, "average": .mid,
        "headwind": .bad, "negative": .bad, "weak": .bad, "weakness": .bad,
    ]

    /// A text that is only a rating word, such as POSITIVE or Weak; nil for any other text.
    public static func of(word: String) -> AnalysisTone? {
        words[word.trimmingCharacters(in: .whitespaces).lowercased()]
    }

    /// Ratings where more is better; for every other rating (risk, valuation, cost, rivalry) more is worse.
    private static let betterWhenHigh = ["attractiveness", "opportunity", "diversification", "quality"]
    private static let ratings = ["level", "risk", "rating", "valuation", "cost", "intensity"]

    /// A rating with its name, such as "Risk level" and "Very high"; nil when either is not on a known scale.
    public static func of(rating: String, named label: String) -> AnalysisTone? {
        let name = label.lowercased()
        let isBetter = betterWhenHigh.contains { name.contains($0) }
        guard isBetter || ratings.contains(where: { name.contains($0) }) else { return nil }
        switch rating.trimmingCharacters(in: .whitespaces).lowercased() {
        case "low", "cheap", "attractive": return isBetter ? .caution : .good
        case "medium", "moderate", "fair": return .mid
        case "high", "expensive": return isBetter ? .good : .caution
        case "very high": return isBetter ? .good : .bad
        default: return nil
        }
    }

    /// A part named after one side only, such as "Key strengths"; nil for "Strengths and weaknesses".
    public static func of(title: String) -> AnalysisTone? {
        func has(_ pattern: String) -> Bool {
            title.range(of: "\\b(\(pattern))\\b", options: [.regularExpression, .caseInsensitive]) != nil
        }
        let isGood = has("strengths?|tailwinds?|positives|pros")
        let isBad = has("weakness(es)?|headwinds?|negatives|cons|red flags?")
        return isGood == isBad ? nil : isGood ? .good : .bad
    }
}

extension ReportFact {
    public var tone: AnalysisTone? { AnalysisTone.of(word: value) ?? label.flatMap { AnalysisTone.of(rating: value, named: $0) } }
}

extension ReportSection {
    /// A line named after one side (the SWOT) counts by its own name, any other by the name of its section, and one in a neutral
    /// section by its own rating: a tailwind, a high risk or a "Risk level".
    public func tone(of line: ReportLine) -> AnalysisTone? {
        line.title.flatMap(AnalysisTone.of(title:)) ?? AnalysisTone.of(title: title)
            ?? line.title.flatMap { AnalysisTone.of(rating: line.text, named: $0) }
            ?? line.facts.lazy.compactMap(\.tone).first
    }
}

extension RatingGauge {
    public var tone: AnalysisTone? { AnalysisTone.of(rating: level, named: label) }
}

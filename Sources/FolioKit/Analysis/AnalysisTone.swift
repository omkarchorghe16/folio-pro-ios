import Foundation

/// The colour of a finding: green, yellow or red. The word beside it always says the same. The rules are those of the web app's
/// `analysis-tone.ts`; change both.
public enum AnalysisTone: Equatable, Sendable {
    case good, mid, bad

    private static let words: [String: AnalysisTone] = [
        "tailwind": .good, "positive": .good, "strong": .good, "strength": .good,
        "neutral": .mid, "mixed": .mid, "average": .mid,
        "headwind": .bad, "negative": .bad, "weak": .bad, "weakness": .bad,
    ]

    /// A text that is only a rating word, such as POSITIVE or Weak; nil for any other text.
    public static func of(word: String) -> AnalysisTone? {
        words[word.trimmingCharacters(in: .whitespaces).lowercased()]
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
    public var tone: AnalysisTone? { AnalysisTone.of(word: value) }
}

extension ReportSection {
    /// A line named after one side (the SWOT) counts by its own name, any other by the name of its section.
    public func tone(of line: ReportLine) -> AnalysisTone? {
        line.title.flatMap(AnalysisTone.of(title:)) ?? AnalysisTone.of(title: title)
    }
}

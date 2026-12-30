import Foundation

/// Which end of a figure is the good one. Figures where that depends on the reader (P/E, size, beta) have none.
enum BetterWhen: Sendable { case higher, lower }

/// AIs name the same figure differently. The rules are those of the web app's `compare-labels.ts`; change both together.
enum CompareLabels {
    private static let wordings: [(String, String)] = [
        ("[‐‑‒–—]", "-"),
        (#"\b(\d+)[ -]?(years?|yr?s?)\b"#, "$1y"),
        (#"\b(\d+)[ -]?(months?|m)\b"#, "$1m"),
        (#"\b(\d+)[ -]?(weeks?|w)\b"#, "$1w"),
        (#"\b(fy ?\d+|ttm|yoy|\d{4}-\d\d-\d\d)\b"#, " "),
        (#"\breturn on equity\b"#, "roe"),
        (#"\breturn on capital employed\b"#, "roce"),
        (#"\breturn on assets\b"#, "roa"),
        (#"\bprice[ -]to[ -]earnings\b|\bp/e\b"#, "pe"),
        (#"\bprice[ -]to[ -]book( value)?\b|\bp/b\b"#, "pb"),
        (#"\bev ?(/|to) ?ebitda\b"#, "evebitda"),
        (#"\bmarket (capitali[sz]ation|cap|value)\b"#, "marketcap"),
        (#"\bassets under management\b|\bfund size\b"#, "aum"),
        (#"\b(holdings count|number of holdings)\b"#, "holdings"),
        (#"\b(inception|launch) date\b"#, "launch"),
        (#"\bnet income\b"#, "net profit"),
        (#"\bnet profit margin\b"#, "net margin"),
        (#"\b(standard deviation|(annuali[sz]ed )?volatility)\b"#, "volatility"),
        (#"\b(max|maximum|largest|biggest) (drawdown|fall)\b"#, "drawdown"),
        // A CAGR without its period covers several years: not the same as one year's growth.
        (#"^(?!.*\b\d+y\b)(.*)\bcagr\b"#, "$1growth multiyear"),
        (#"\bcagr\b"#, "growth"),
        (#"\b(annuali[sz]ed|ann)\b"#, "annualized"),
        (#"\b(trailing|annual|ratio|direct|to|of|the|a|vs)\b"#, " "),
        ("[^a-z0-9]+", " "),
    ]

    /// What a figure is about, whatever the AI called it, so that "Market Cap" and "Market Value" share a row. A period stays part
    /// of it: a 3-year figure never sits beside a 5-year one.
    static func key(_ label: String) -> String {
        let text = wordings.reduce(label.lowercased()) { value, wording in
            value.replacingOccurrences(of: wording.0, with: wording.1, options: .regularExpression)
        }
        let words = Set(text.split(separator: " ")).sorted().joined(separator: " ")
        return words.isEmpty ? label.trimmingCharacters(in: .whitespaces).lowercased() : words
    }

    private static let higher: Set = [
        "roe", "roce", "roa", "growth revenue", "earnings growth", "eps growth", "gross margin", "margin net", "margin operating",
        "ebitda margin", "ebit margin", "fcf margin", "coverage interest", "sharpe", "sortino", "alpha",
    ]
    private static let lower: Set = ["expense", "error tracking", "debt equity", "drawdown"]

    static func better(_ key: String) -> BetterWhen? {
        let name = key.split(separator: " ").filter { $0.wholeMatch(of: /\d+[ymw]/) == nil }.joined(separator: " ")
        return higher.contains(name) ? .higher : lower.contains(name) ? .lower : nil
    }

    /// A return period in one spelling: "1Y", "1-Year" and "1 Year" are all "1 year". Nil when the text is not a period alone.
    static func period(_ text: String) -> String? {
        let plain = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard let match = plain.wholeMatch(of: /(\d+)[ \-‑]?(y|m|w|d)[a-z]*\.?\s*\(?(ann\.?|annuali[sz]ed|cagr|p\.?a\.?|a year)?\)?/),
              let unit = ["y": "year", "m": "month", "w": "week", "d": "day"][String(match.2)] else { return nil }
        return "\(match.1) \(unit)\(match.1 == "1" ? "" : "s")\(match.3 == nil ? "" : " a year")"
    }

    /// The number of a text and its unit; nil when it holds no number, more than one, or an amount of money.
    static func number(_ text: String) -> (value: Double, isPercent: Bool)? {
        let plain = text.replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: #"(\d),(?=\d)"#, with: "$1", options: .regularExpression)
        let numbers = plain.matches(of: /-?\d+(\.\d+)?/)
        let isMoney = plain.range(of: #"[₹$€£]|\b(rs|inr|usd|cr|crore|million|billion)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        guard numbers.count == 1, !isMoney, let value = Double(numbers[0].0) else { return nil }
        return (value, plain.contains("%"))
    }
}

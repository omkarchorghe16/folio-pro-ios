import Foundation

/// A part of an analysis that is text or findings; `title` names a part that the prompt chose freely.
public struct CompareText: Equatable, Sendable {
    public let title: String?
    public let lines: [ReportLine]
}

/// One subject of the two AI analyses: the figures side by side, and what each says about it.
public struct CompareTopic: Equatable, Identifiable, Sendable {
    public let title: String
    public let rows: [ComparisonRow]
    public let first: [CompareText]
    public let second: [CompareText]
    public var id: String { title }

    public func texts(_ side: CompareSide) -> [CompareText] { side == .first ? first : second }
    public var hasTexts: Bool { !first.isEmpty || !second.isEmpty }

    /// Both analyses in the reading order of every analysis; a part neither has is left out. The parts a prompt named freely have
    /// other titles in every analysis, so they are lined up by what they are about.
    static func compare(_ first: AnalysisParts?, _ second: AnalysisParts?, order: [AnalysisReport.Place]) -> [CompareTopic] {
        func topic(_ title: String, _ left: Half, _ right: Half) -> CompareTopic? {
            let rows = CompareFact.rows(left.facts, right.facts)
            guard !rows.isEmpty || !left.texts.isEmpty || !right.texts.isEmpty else { return nil }
            return CompareTopic(title: title, rows: rows, first: left.texts, second: right.texts)
        }
        return order.compactMap { place in
            switch place {
            // Every stock of an ETF is a list to look things up in, not to compare.
            case .part("All stocks"): nil
            case let .part(title): topic(title, Half(first?.fixed.first { $0.title == title }), Half(second?.fixed.first { $0.title == title }))
            case let .open(stage): topic(stage.title, Half(first?.open ?? [], stage), Half(second?.open ?? [], stage))
            }
        }
    }

    /// What one side has on a topic.
    private struct Half {
        var facts: [CompareFact] = []
        var texts: [CompareText] = []

        init(_ section: ReportSection?) {
            guard let section else { return }
            var lines: [ReportLine] = []
            for line in section.lines {
                let read = CompareFact.read(line, in: section.title)
                facts += read.facts
                if let rest = read.rest { lines.append(rest) }
            }
            if !lines.isEmpty { texts = [CompareText(title: nil, lines: lines)] }
        }

        init(_ open: [ReportSection], _ stage: ReadingStage) {
            texts = open.filter { ReadingStage.of(title: $0.title) == stage }.map { CompareText(title: $0.title, lines: $0.lines) }
        }
    }
}

/// The two kinds of sections of an analysis.
struct AnalysisParts: Equatable, Sendable {
    let fixed: [ReportSection]
    let open: [ReportSection]
}

private extension ReadingStage {
    var title: String {
        switch self {
        case .business: "More on the business"
        case .numbers: "More on the numbers"
        case .position: "More on its position"
        case .price: "More on the price"
        case .growth: "More on growth"
        case .risk: "More on the risks"
        case .more: "News and more"
        }
    }
}

extension CompareFact {
    private static let ratings: [String: BetterWhen] = [
        "attractiveness": .higher, "opportunity": .higher, "risk level": .lower, "valuation": .lower, "cost": .lower,
    ]
    private static let ranks: [String: Double] = [
        "low": 1, "medium": 2, "high": 3, "very high": 4, "cheap": 1, "fair": 2, "expensive": 3, "weak": 1, "average": 2, "strong": 3,
    ]
    /// Shares of a whole: matched by their own name, and never better or worse.
    private static let shares: Set = ["Revenue split", "Sectors"]
    /// Sections whose lines are figures also when the value is too long for a chip.
    private static let figures: Set = ["Key facts", "Figures", "Performance", "Share price", "Tokenomics"]

    /// The figures of one line of an analysis, and what is left of it as text.
    static func read(_ line: ReportLine, in section: String) -> (facts: [CompareFact], rest: ReportLine?) {
        guard let title = line.title else { return ([], line) }
        let text = line.text.isEmpty ? nil : line.text
        switch section {
        case "Verdict":
            let key = title.lowercased()
            return ([CompareFact(key: key, label: title, value: line.text, rank: ranks[line.text.lowercased()], better: ratings[key])], nil)
        case "Fundamentals":
            return fundamentals(line, group: title)
        case "Order book" where !line.facts.contains { $0.label == nil }:
            return ([named("Order book", title)] + line.facts.map { named($0.label ?? "", $0.value) }, nil)
        case "Holdings":
            let ticker = line.facts.first { $0.label == "Ticker" }?.value
            let weight = line.facts.first { $0.label == "Weight" }?.value ?? PriceFormat.missing
            return ([CompareFact(key: (ticker ?? title).lowercased(), label: title, value: weight)], nil)
        default: break
        }
        if line.facts.count == 1, let fact = line.facts.first, fact.label == nil {
            if shares.contains(section) { return ([CompareFact(key: title.lowercased(), label: title, value: fact.value)], nil) }
            if let period = CompareLabels.period(title) { return ([yearly(period, fact.value, note: text)], nil) }
            return ([named(title, fact.value, note: text)], nil)
        }
        // A long value is the first paragraph; anything as long as a sentence reads better as text.
        if figures.contains(section), line.facts.isEmpty, let text {
            let parts = text.components(separatedBy: "\n\n")
            if parts[0].count <= 70 { return ([named(title, parts[0], note: parts.count > 1 ? parts[1] : nil)], nil) }
        }
        return ([], line)
    }

    /// Over several years one AI writes the total and another the yearly figure without saying which, so no side is marked then.
    private static func yearly(_ period: String, _ value: String, note: String?) -> CompareFact {
        let isClear = period == "1 year" || period.hasSuffix("a year") || !period.contains("year")
        return CompareFact(key: "return \(period)", label: "Return, \(period)", value: value, note: note, better: isClear ? .higher : nil)
    }

    /// A group of the fundamentals: its rating, its figures with their notes, and what is longer than a figure.
    private static func fundamentals(_ line: ReportLine, group: String) -> (facts: [CompareFact], rest: ReportLine?) {
        var left = line.text.isEmpty ? [] : line.text.components(separatedBy: "\n\n")
        let facts = line.facts.map { fact -> CompareFact in
            guard let label = fact.label else {
                return CompareFact(key: "rating \(group.lowercased())", label: "\(group) rating", value: fact.value,
                                   rank: ranks[fact.value.lowercased()], better: .higher)
            }
            let start = "\(label): "
            let note = left.firstIndex { $0.hasPrefix(start) }.map { String(left.remove(at: $0).dropFirst(start.count)) }
            return named(label, fact.value, note: note)
        }
        guard !left.isEmpty else { return (facts, nil) }
        return (facts, ReportLine(id: line.id, title: group, text: left.joined(separator: "\n\n"), symbol: nil))
    }
}

import Foundation

public enum CompareSide: Int, CaseIterable, Identifiable, Sendable {
    case first, second
    public var id: Int { rawValue }
}

/// One figure of both sides; a side without it shows a dash.
public struct ComparisonRow: Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let first: String
    public let second: String
    /// What the AI added to the figure, or its own name for it when the years differ.
    public let firstNote: String?
    public let secondNote: String?
    /// The side with the better figure; nil when it is the same, unknown or a matter of taste.
    public let better: CompareSide?

    public init(id: String? = nil, label: String, first: String, second: String, firstNote: String? = nil, secondNote: String? = nil,
                better: CompareSide? = nil) {
        self.id = id ?? label
        self.label = label
        self.first = first
        self.second = second
        self.firstNote = firstNote
        self.secondNote = secondNote
        self.better = better
    }

    public func value(_ side: CompareSide) -> String { side == .first ? first : second }
    public func note(_ side: CompareSide) -> String? { side == .first ? firstNote : secondNote }
}

public struct ComparisonGroup: Equatable, Identifiable, Sendable {
    public let title: String
    public let rows: [ComparisonRow]
    public var id: String { title }
}

/// One named figure of one side.
struct CompareFact: Equatable, Sendable {
    let key: String
    let label: String
    let value: String
    var note: String?
    /// The place of a rating on its scale; other figures are read from their text.
    var rank: Double?
    var better: BetterWhen?

    /// A figure as an AI wrote it.
    static func named(_ label: String, _ value: String, note: String? = nil) -> CompareFact {
        let key = CompareLabels.key(label)
        return CompareFact(key: key, label: label, value: value, note: note, better: CompareLabels.better(key))
    }

    private var amount: (value: Double, isPercent: Bool)? { rank.map { ($0, false) } ?? CompareLabels.number(value) }

    /// One row per figure: first what both sides have, then what only one of them has.
    static func rows(_ first: [CompareFact], _ second: [CompareFact]) -> [ComparisonRow] {
        let (left, right) = (keyed(first), keyed(second))
        let ofRight = Dictionary(uniqueKeysWithValues: right.map { ($0.key, $0.fact) })
        let ofLeft = Set(left.map(\.key))
        let shared = left.filter { ofRight[$0.key] != nil }, alone = left.filter { ofRight[$0.key] == nil }
        return (shared + alone).map { row($0.key, $0.fact, ofRight[$0.key]) }
            + right.filter { !ofLeft.contains($0.key) }.map { row($0.key, nil, $0.fact) }
    }

    /// Two figures of one side with the same key (revenue of two years) both stay: the later one is found by its own name.
    private static func keyed(_ facts: [CompareFact]) -> [(key: String, fact: CompareFact)] {
        var taken: Set<String> = []
        return facts.compactMap { fact in
            for key in [fact.key, fact.label.lowercased()] where taken.insert(key).inserted { return (key, fact) }
            return nil
        }
    }

    private static func row(_ key: String, _ first: CompareFact?, _ second: CompareFact?) -> ComparisonRow {
        var secondNote = second?.note
        // Unlike years or periods in the two names must not be mistaken for the same.
        if let first, let second, first.label != second.label, (first.label + second.label).contains(where: \.isNumber) {
            secondNote = [second.label, second.note].compactMap { $0 }.joined(separator: " · ")
        }
        return ComparisonRow(id: key, label: (first ?? second)?.label ?? key, first: first?.value ?? PriceFormat.missing,
                             second: second?.value ?? PriceFormat.missing, firstNote: first?.note, secondNote: secondNote,
                             better: betterSide(first, second))
    }

    static func betterSide(_ first: CompareFact?, _ second: CompareFact?) -> CompareSide? {
        guard let first, let second, let better = first.better, better == second.better,
              let left = first.amount, let right = second.amount, left.isPercent == right.isPercent, left.value != right.value
        else { return nil }
        // A fall is written as 18% or -18%; a negative debt ratio means lost equity, not little debt.
        if first.key.contains("drawdown") { return abs(left.value) < abs(right.value) ? .first : .second }
        if better == .lower, left.value < 0 || right.value < 0 { return nil }
        return (left.value > right.value) == (better == .higher) ? .first : .second
    }
}

import Foundation

/// One bar or column: what it is, how long it is and the figure as shown.
public struct ChartPoint: Equatable, Sendable {
    public let label: String
    public let value: Double
    public let display: String
    /// An estimate of a year to come, drawn lighter.
    public let isForecast: Bool

    public init(label: String, value: Double, display: String, isForecast: Bool = false) {
        self.label = label
        self.value = value
        self.display = display
        self.isForecast = isForecast
    }

    var lineTitle: String { isForecast ? "\(label) (forecast)" : label }
}

/// One part of a whole. The first six have a color of their own; the later ones share a grey slice.
public struct SharePart: Equatable, Sendable {
    public let name: String
    public let percent: Double?
    /// Its slice, 0 to 6; nil when it has no share to draw.
    public let slot: Int?
}

/// A rating as filled steps, such as 2 of 3.
public struct RatingGauge: Equatable, Sendable {
    public let label: String
    public let level: String
    public let filled: Int
    public let steps: Int
}

/// A picture of the figures of a section; the web app draws the same ones (`sector-charts.ts`, `stock-charts.ts`, `column-bars.ts`).
public struct ReportChart: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Amounts over time.
        case columns([ChartPoint])
        /// Amounts to compare; a change is green or red by its sign.
        case bars([ChartPoint], isChange: Bool)
        case shares([SharePart])
        case gauges([RatingGauge])
    }

    public let kind: Kind
    public let title: String?
    /// The lines that say no more than the chart does, so they are not shown again below it.
    public let lineIDs: Set<Int>

    /// The chart stands for the last lines of `lines` when they are exactly its points and hold nothing but a name and one figure.
    init(_ kind: Kind, title: String? = nil, after lines: [ReportLine]) {
        self.kind = kind
        self.title = title
        let names = kind.names
        let last = lines.suffix(names.count)
        let isSame = last.compactMap(\.title).sorted() == names.sorted()
        lineIDs = isSame && last.allSatisfy(\.isOneFigure) ? Set(last.map(\.id)) : []
    }

    /// A chart on its own, for the previews.
    public init(preview kind: Kind) { self.init(kind, after: []) }

    /// What VoiceOver reads: every name with its figure.
    public var spoken: String {
        let parts: [String] = switch kind {
        case let .columns(points), let .bars(points, _): points.map { "\($0.lineTitle) \($0.display)" }
        case let .shares(shares): shares.map { "\($0.name) \($0.percent.map(Self.percent) ?? "not given")" }
        case let .gauges(gauges): gauges.map { "\($0.label) \($0.level)" }
        }
        return parts.joined(separator: ", ")
    }

    static func percent(_ value: Double) -> String { (JSONValue.number(value).text ?? "") + "%" }
}

extension ReportChart.Kind {
    var names: [String] {
        switch self {
        case let .columns(points), let .bars(points, _): points.map(\.lineTitle)
        case let .shares(shares): shares.map(\.name)
        case let .gauges(gauges): gauges.map(\.label)
        }
    }
}

extension ReportLine {
    var isOneFigure: Bool { symbol == nil && facts.count + (text.isEmpty ? 0 : 1) <= 1 && text.count <= 40 }
}

// The charts of the fixed parts; nil when there is too little to draw.
extension ReportChart {
    /// Slices with a color of their own; the next slice is everything else.
    static let ownSlices = 6

    static func shares(_ values: JSONValue, name: String, percent: String) -> Kind? {
        var drawn = 0
        let parts = values.list.compactMap { value -> SharePart? in
            guard let title = value[name].text else { return nil }
            let share = value[percent].number
            guard let share, share > 0 else { return SharePart(name: title, percent: share, slot: nil) }
            defer { drawn += 1 }
            return SharePart(name: title, percent: share, slot: min(drawn, ownSlices))
        }
        return drawn > 1 ? .shares(parts) : nil
    }

    /// Changes in percent, such as returns by period or growth by industry.
    static func changes(_ values: JSONValue, name: String, percent: String, fastestFirst: Bool = false) -> Kind? {
        let points = values.list.compactMap { value -> ChartPoint? in
            // A year is a number, and "2,024" is not how it is written.
            guard let title = value[name].number.map({ "\(Int($0))" }) ?? value[name].text, let change = value[percent].number else { return nil }
            return ChartPoint(label: title, value: change, display: (change > 0 ? "+" : "") + Self.percent(change))
        }
        guard points.count > 1 else { return nil }
        return .bars(fastestFirst ? points.sorted { $0.value > $1.value } : points, isChange: true)
    }

    static func countryShares(_ countries: JSONValue) -> Kind? {
        let points = countries.list.compactMap { value -> ChartPoint? in
            guard let name = value["country"].text, let share = value["sharePercent"].number else { return nil }
            return ChartPoint(label: name, value: share, display: percent(share))
        }
        return points.count > 1 ? .bars(points.sorted { $0.value > $1.value }, isChange: false) : nil
    }

    static func columns(_ points: [ChartPoint]) -> Kind? {
        points.count > 1 && Set(points.map(\.label)).count == points.count ? .columns(points) : nil
    }

    static func marketSize(_ size: JSONValue) -> Kind? {
        let unit = size["unit"].text ?? ""
        return columns(size["points"].list.compactMap { point in
            guard let year = point["year"].number, let value = point["value"].number, let text = point["value"].text else { return nil }
            return ChartPoint(label: "\(Int(year))", value: value, display: "\(text) \(unit)", isForecast: point["forecast"] == .bool(true))
        })
    }

    private static let levels = ["LOW": 1, "CHEAP": 1, "MEDIUM": 2, "FAIR": 2, "HIGH": 3, "EXPENSIVE": 3, "VERY_HIGH": 4]

    /// The ratings of a stock's verdict; nil when one has a word that is not on the scale.
    static func verdict(_ verdict: JSONValue) -> Kind? {
        var gauges: [RatingGauge] = []
        for (label, key, steps) in [("Attractiveness", "attractiveness", 3), ("Risk level", "riskLevel", 4), ("Valuation", "valuation", 3),
                                    ("Opportunity", "opportunity", 3)] {
            guard let word = verdict[key].word, let code = verdict[key].text else { continue }
            guard let filled = levels[code], filled <= steps else { return nil }
            gauges.append(RatingGauge(label: label, level: word, filled: filled, steps: steps))
        }
        return gauges.count > 1 ? .gauges(gauges) : nil
    }
}

/// Finds the column of a table that can be drawn: at least two cells hold a number, every filled cell is a number, and all have
/// the same currency and unit. The first column names the rows, and years are not amounts (`column-bars.ts` on the web).
enum ColumnFigures {
    private static var figure: Regex<(Substring, Substring, Substring?, Substring, Substring, Substring)> {
        /^\s*~?\s*([+\-−]?)\s*(US\$|\$|₹|Rs\.?|INR|USD)?\s*([+\-−]?)([\d,]+(?:\.\d+)?)\s*(.*?)\s*$/.ignoresCase()
    }

    static func first(of rows: [[String]]) -> (column: Int, points: [ChartPoint])? {
        // More rows make a chart longer than the table is useful for.
        guard (2...12).contains(rows.count), let width = rows.map(\.count).max(), width > 1 else { return nil }
        for column in 1..<width {
            var points: [ChartPoint] = []
            var units: Set<String> = []
            var isAmount = true
            for row in rows where row.indices.contains(column) {
                let cell = row[column].trimmingCharacters(in: .whitespaces)
                if cell.isEmpty || ["—", "-", "n/a", "na", "not available"].contains(cell.lowercased()) { continue }
                guard let (value, unit) = number(cell) else { isAmount = false; break }
                units.insert(unit)
                points.append(ChartPoint(label: row[0], value: value, display: cell))
            }
            let areYears = units == ["|"] && points.allSatisfy { $0.value == $0.value.rounded() && (1900...2100).contains($0.value) }
            if isAmount, points.count > 1, units.count == 1, !areYears, points.contains(where: { $0.value != 0 }) { return (column, points) }
        }
        return nil
    }

    static func number(_ cell: String) -> (value: Double, unit: String)? {
        // A range such as "10-12" or a second number is not one amount.
        guard let match = cell.wholeMatch(of: figure), !match.5.contains(where: \.isNumber),
              let value = Double(match.4.replacing(",", with: "")) else { return nil }
        let isNegative = (match.1 + match.3).contains { $0 == "-" || $0 == "−" }
        return (isNegative ? -value : value, "\(match.2 ?? "")|\(match.5)".lowercased())
    }
}

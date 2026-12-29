import Foundation

/// The one figure in the colored badge at the end of a stock's row. A tap on any badge shows the next one in every row.
public struct RowFigure: Equatable, Sendable {
    public let label: String
    public let text: String
    /// Up is green and down is red; nil for a figure that is neither, such as a market cap.
    public let direction: Quote.Direction?

    public init(label: String, text: String, direction: Quote.Direction? = nil) {
        self.label = label
        self.text = text
        self.direction = direction
    }

    /// A figure whose sign says gain or loss.
    public init(label: String, text: String, sign value: Double?) {
        self.init(label: label, text: text, direction: value.map { $0 == 0 ? .flat : ($0 > 0 ? .up : .down) } ?? .flat)
    }

    /// The figure named `label`, or the first one when a row does not have it (a column that is no longer chosen).
    public static func shown(_ label: String, in figures: [RowFigure]) -> RowFigure? {
        figures.first { $0.label == label } ?? figures.first
    }

    /// The label after `label`, and from the last back to the first.
    public static func next(after label: String, in figures: [RowFigure]) -> String {
        guard let first = figures.first else { return label }
        let index = figures.firstIndex { $0.label == label } ?? 0
        return figures.count > index + 1 ? figures[index + 1].label : first.label
    }

    /// Percent and amount of the day.
    public static func day(_ quote: Quote?) -> [RowFigure] {
        [RowFigure(label: "Day change %", text: PriceFormat.percent(quote?.changePercent), sign: quote?.changePercent),
         RowFigure(label: "Day change", text: PriceFormat.change(quote?.change), sign: quote?.change)]
    }

    /// Total gain and day change of a holding; `mask` replaces amounts of money while they are hidden.
    public static func holding(_ row: HoldingRow, mask: String?) -> [RowFigure] {
        [RowFigure(label: "Total gain %", text: PriceFormat.percent(row.profitPercent), sign: row.profitPercent),
         RowFigure(label: "Total gain", text: row.profit != nil ? mask ?? PriceFormat.change(row.profit) : PriceFormat.missing, sign: row.profit),
         RowFigure(label: "Day change %", text: PriceFormat.percent(row.dayChangePercent), sign: row.dayChangePercent)]
    }
}

extension HoldingRow {
    /// The holdings that moved most today, up or down; those without a day percent or that did not move are left out.
    public static func movers(_ rows: [HoldingRow], limit: Int) -> [HoldingRow] {
        Array(rows.filter { ($0.dayChangePercent ?? 0) != 0 }
            .sorted { abs($0.dayChangePercent ?? 0) > abs($1.dayChangePercent ?? 0) }.prefix(limit))
    }
}

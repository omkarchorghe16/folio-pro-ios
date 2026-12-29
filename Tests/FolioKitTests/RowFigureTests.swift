import Testing
@testable import FolioKit

struct RowFigureTests {
    private func row(_ id: Int, percent: Double?, quantity: Double? = 10) -> HoldingRow {
        HoldingRow(holding: StockHolding(id: id, currency: "USD", symbol: "S\(id)", name: "S\(id)", quantity: quantity, averageCost: 80),
                   quote: Quote(symbol: "S\(id)", price: 100, changePercent: percent))
    }

    @Test func aTapGoesThroughTheFiguresAndBackToTheFirst() {
        let figures = RowFigure.day(Quote(symbol: "A", price: 10, change: -1, changePercent: -9))
        #expect(RowFigure.shown("", in: figures)?.label == "Day change %", "nothing chosen yet")
        #expect(RowFigure.next(after: "Day change %", in: figures) == "Day change")
        #expect(RowFigure.next(after: "Day change", in: figures) == "Day change %")
        #expect(RowFigure.next(after: "A column no longer chosen", in: figures) == "Day change")
        #expect(RowFigure.shown("A column no longer chosen", in: figures) == figures[0])
        #expect(RowFigure.next(after: "x", in: []) == "x" && RowFigure.shown("x", in: []) == nil)
    }

    @Test func theSignSaysGainOrLossAndAMissingFigureIsNeutral() {
        #expect(RowFigure.day(Quote(symbol: "A", change: 0, changePercent: 1)).map(\.direction) == [.up, .flat])
        #expect(RowFigure.day(nil).map(\.direction) == [.flat, .flat] && RowFigure.day(nil)[0].text == "—")
    }

    @Test func hiddenAmountsAreMaskedButPercentsStay() {
        #expect(RowFigure.holding(row(1, percent: 2), mask: "••").map(\.text) == ["+25.00%", "••", "+2.00%"])
        #expect(RowFigure.holding(row(1, percent: 2), mask: nil)[1].text == "+200.00")
        #expect(RowFigure.holding(row(1, percent: 2, quantity: nil), mask: "••")[1].text == "—", "nothing to hide")
    }

    @Test func moversAreTheLargestMovesInEitherDirection() {
        let rows = [row(1, percent: 1), row(2, percent: -5), row(3, percent: nil), row(4, percent: 0), row(5, percent: 3)]
        #expect(HoldingRow.movers(rows, limit: 2).map(\.id) == [2, 5])
        #expect(HoldingRow.movers(rows, limit: 9).map(\.id) == [2, 5, 1])
    }
}

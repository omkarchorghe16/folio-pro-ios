import FolioKit
import SwiftUI

extension Amounts {
    /// Whole rupees; masked while amounts are hidden.
    func rupees(_ value: Double?) -> String { hidden && value != nil ? Self.mask : FundFormat.money(value) }
    func rupeesChange(_ value: Double?) -> String { hidden && value != nil ? Self.mask : FundFormat.signedMoney(value) }
    func units(_ value: Double?) -> String { hidden && value != nil ? Self.mask : FundFormat.units(value) }

    /// The badge of a fund you hold or sold: a tap goes from the percent to the rupees and to the yearly return.
    func gains(_ gain: FundGain, yearlyReturn: Double?) -> [RowFigure] {
        [RowFigure(label: "Profit %", text: PriceFormat.percent(gain.profitPercent), sign: gain.profitPercent),
         RowFigure(label: "Profit", text: rupeesChange(gain.profit), sign: gain.profit),
         RowFigure(label: "Yearly return", text: PriceFormat.percent(yearlyReturn), sign: yearlyReturn)]
    }
}

extension Color {
    /// Green for a gain, red for a loss.
    static func gain(_ value: Double?) -> Color {
        guard let value, value != 0 else { return Theme.text }
        return value > 0 ? Theme.positive : Theme.negative
    }
}

/// The value of all funds with the profit, the yearly return and what was invested.
struct FundTotalsCard: View {
    let model: OwnFundsModel
    @Environment(\.amountsHidden) private var amountsHidden

    var body: some View {
        let amounts = Amounts(hidden: amountsHidden)
        let totals = model.totals
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(amounts.rupees(totals.currentValue)).font(.title2.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                if model.isLoadingFunds {
                    ProgressView().controlSize(.small).accessibilityLabel("Loading the latest NAVs")
                } else if model.monthlySips > 0 {
                    Text("SIPs \(amounts.rupees(model.monthlySips)) a month").font(.caption2).foregroundStyle(Theme.muted)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { figures(totals, amounts) }
                VStack(alignment: .leading, spacing: 4) { figures(totals, amounts) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func figures(_ totals: FundTotals, _ amounts: Amounts) -> some View {
        StatColumn(label: "Profit", value: "\(amounts.rupeesChange(totals.gain.profit)) (\(PriceFormat.percent(totals.gain.profitPercent)))",
                   color: .gain(totals.gain.profit))
        StatColumn(label: "Yearly return", value: PriceFormat.percent(totals.yearlyReturn), color: .gain(totals.yearlyReturn))
        StatColumn(label: "Invested", value: amounts.rupees(totals.invested))
    }
}

/// The mutual funds as one line of the India portfolio; a tap opens them.
struct OwnFundsLine: View {
    let model: OwnFundsModel
    let open: () -> Void
    @AppStorage("folio.fundFigure") private var figureLabel = ""
    @Environment(\.amountsHidden) private var amountsHidden

    var body: some View {
        let amounts = Amounts(hidden: amountsHidden)
        let figures = model.positions.isEmpty ? [] : amounts.gains(model.totals.gain, yearlyReturn: model.totals.yearlyReturn)
        let figure = RowFigure.shown(figureLabel, in: figures)
        CompactStockRow(symbol: "Mutual funds", detail: detail, value: model.positions.isEmpty ? "" : amounts.rupees(model.totals.currentValue),
                        isLoading: model.state == .loading || model.isLoadingFunds, figure: figure, open: open) {
            figureLabel = RowFigure.next(after: figure?.label ?? "", in: figures)
        }
    }

    private var detail: String {
        switch model.state {
        case .idle, .loading: "Loading…"
        case .failed: "Could not be loaded. Tap to try again"
        case .loaded where model.positions.isEmpty: model.sold.isEmpty ? "SIPs and lump sums you bought" : "All sold"
        case .loaded: "\(model.positions.count) \(model.positions.count == 1 ? "fund" : "funds"), not in the total above"
        }
    }
}

/// One habit to look at: what was found, and after a tap the funds it is about and how to read it.
struct FundPatternSection: View {
    let pattern: FundPattern

    var body: some View {
        Section {
            DisclosureGroup {
                ForEach(pattern.rows) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.name).font(.footnote.weight(.semibold))
                            Spacer(minLength: 8)
                            Text(row.value).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Color.gain(row.sign))
                                .layoutPriority(1)
                        }
                        Text(row.detail).font(.caption).foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    .compactRow()
                }
                Text(pattern.note).font(.caption).foregroundStyle(Theme.muted).padding(.vertical, 4).compactRow()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: symbol.name).foregroundStyle(symbol.color).accessibilityLabel(symbol.meaning)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pattern.title).font(.subheadline.weight(.semibold))
                        Text(pattern.finding).font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
            .compactRow()
        }
    }

    private var symbol: (name: String, color: Color, meaning: String) {
        switch pattern.tone {
        case .watch: ("exclamationmark.triangle.fill", Theme.accent, "Worth a look")
        case .fine: ("checkmark.circle.fill", Theme.positive, "Nothing stands out")
        case .unknown: ("minus.circle", Theme.muted, "Nothing to judge yet")
        }
    }
}

/// A day up to today, kept as the text the backend uses.
struct DayField: View {
    let label: String
    @Binding var day: String

    init(_ label: String, day: Binding<String>) {
        self.label = label
        _day = day
    }

    var body: some View {
        DatePicker(label, selection: Binding(get: { FundDay.date(day) ?? Date() }, set: { day = FundDay.text($0) }), in: ...Date(),
                   displayedComponents: .date)
    }
}

/// A number typed on the right of its label.
struct NumberField: View {
    let label: String
    let prompt: String
    @Binding var text: String

    init(_ label: String, prompt: String, text: Binding<String>) {
        self.label = label
        self.prompt = prompt
        _text = text
    }

    var body: some View {
        LabeledField(label) {
            TextField(label, text: $text, prompt: Text(prompt)).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        }
    }
}

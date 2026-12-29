import Charts
import FolioKit
import SwiftUI

/// The text colors of a chart: light on the dark screen, dark on the white page of a PDF.
struct ChartInk {
    let text: Color
    let muted: Color
    let track: Color

    static let screen = ChartInk(text: Theme.text, muted: Theme.muted, track: Theme.border)
    static let paper = ChartInk(text: Theme.paperText, muted: Theme.paperMuted, track: Theme.paperBorder)
}

/// The chart of an analysis section. Every figure is written beside its mark, so nothing depends on the colors.
struct ReportChartView: View {
    let chart: ReportChart
    var ink = ChartInk.screen
    /// The name of the point being read aloud.
    var readLine: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title = chart.title { Text(title).font(.caption).foregroundStyle(ink.muted) }
            switch chart.kind {
            case let .columns(points): ColumnsChart(points: points, ink: ink, readLine: readLine)
            case let .bars(points, isChange): BarsChart(points: points, isChange: isChange, ink: ink, readLine: readLine)
            case let .shares(parts): SharesChart(parts: parts, ink: ink, readLine: readLine)
            case let .gauges(gauges): GaugesView(gauges: gauges, ink: ink, readLine: readLine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([chart.title, "Chart"].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(chart.spoken)
    }
}

private extension Text {
    /// The name of the point being read aloud is marked like a word in a text.
    func marked(_ isRead: Bool, _ color: Color) -> some View {
        foregroundStyle(isRead ? Theme.background : color).background(isRead ? Theme.accent : .clear)
    }
}

/// Amounts over time as columns, each with its figure on top; a forecast is lighter.
private struct ColumnsChart: View {
    let points: [ChartPoint]
    let ink: ChartInk
    let readLine: String?
    @ScaledMetric(relativeTo: .caption2) private var height: CGFloat = 130
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Large figures do not fit above narrow columns: then the same amounts are bars with a line of text each.
        if typeSize.isAccessibilitySize || points.count > 8 {
            BarsChart(points: points, isChange: false, ink: ink, readLine: readLine)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Chart(points, id: \.label) { point in
                    BarMark(x: .value("Period", point.label), y: .value("Amount", point.value), width: .ratio(0.55))
                        .foregroundStyle((isRead(point) ? Theme.accent : Theme.primary).opacity(point.isForecast ? 0.45 : 1))
                        .cornerRadius(3)
                        .annotation(position: .top, spacing: 2) {
                            Text(point.value.formatted(.number.precision(.fractionLength(0...1)))).font(.caption2).foregroundStyle(ink.text)
                        }
                }
                .chartYAxis(.hidden)
                .chartXAxis { AxisMarks { AxisValueLabel().font(.caption2).foregroundStyle(ink.muted) } }
                .frame(height: min(height, 200))
                Text(note).font(.caption2).foregroundStyle(ink.muted)
            }
        }
    }

    private func isRead(_ point: ChartPoint) -> Bool { readLine == (point.isForecast ? "\(point.label) (forecast)" : point.label) }

    /// The unit once, taken from the last figure, and what a lighter column is.
    private var note: String {
        [points.last.map { "Latest: \($0.display)" }, points.contains(where: \.isForecast) ? "lighter: forecast" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// One line per amount: name, bar, figure. The longest bar is the largest amount; a fall is as long as a rise of the same size.
private struct BarsChart: View {
    let points: [ChartPoint]
    let isChange: Bool
    let ink: ChartInk
    let readLine: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let largest = points.map { abs($0.value) }.max() ?? 0
        VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 10 : 6) {
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                let share = largest > 0 ? abs(point.value) / largest : 0
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name(point)).marked(readLine == name(point), ink.muted)
                        Text(point.display).fontWeight(.medium)
                        bar(point, share: share)
                    }
                } else {
                    HStack(spacing: 8) {
                        Text(name(point)).marked(readLine == name(point), ink.muted).lineLimit(2).frame(width: 112, alignment: .leading)
                        bar(point, share: share)
                        Text(point.display).fontWeight(.medium).monospacedDigit().lineLimit(2).multilineTextAlignment(.trailing)
                            .frame(minWidth: 52, maxWidth: 92, alignment: .trailing).fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .font(.caption).foregroundStyle(ink.text)
    }

    private func name(_ point: ChartPoint) -> String { point.isForecast ? "\(point.label) (forecast)" : point.label }

    private func bar(_ point: ChartPoint, share: Double) -> some View {
        GeometryReader { space in
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(color(point).opacity(point.isForecast ? 0.45 : 1))
                .frame(width: max(space.size.width * share, 2))
        }
        .frame(height: 9)
    }

    private func color(_ point: ChartPoint) -> Color {
        if point.value < 0 { return Theme.negative }
        return isChange && point.value > 0 ? Theme.positive : Theme.primary
    }
}

/// Parts of a whole as a ring, with every name and share beside it.
private struct SharesChart: View {
    let parts: [SharePart]
    let ink: ChartInk
    let readLine: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Slice: Identifiable {
        let id: Int
        let percent: Double
    }

    /// The parts after the sixth share one grey slice.
    private var slices: [Slice] {
        Dictionary(grouping: parts.filter { $0.slot != nil }) { $0.slot ?? 0 }
            .map { Slice(id: $0.key, percent: $0.value.compactMap(\.percent).reduce(0, +)) }.sorted { $0.id < $1.id }
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        layout {
            Chart(slices) { slice in
                SectorMark(angle: .value("Share", slice.percent), innerRadius: .ratio(0.6), angularInset: 1)
                    .foregroundStyle(Theme.series(slice.id))
            }
            .chartLegend(.hidden)
            .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Circle().fill(part.slot.map(Theme.series) ?? .clear).frame(width: 8, height: 8)
                        Text(part.name).marked(readLine == part.name, ink.muted).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                        Spacer(minLength: 6)
                        Text(part.percent.map { $0.formatted(.number.precision(.fractionLength(0...1))) + "%" } ?? "—")
                            .fontWeight(.medium).monospacedDigit().foregroundStyle(ink.text)
                    }
                }
            }
            .font(.caption)
        }
    }
}

/// Ratings as filled steps in the colour of the rating, with the word beside them, two in a row.
private struct GaugesView: View {
    let gauges: [RatingGauge]
    let ink: ChartInk
    let readLine: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 20), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
            ForEach(gauges, id: \.label) { gauge in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(gauge.label).marked(readLine == gauge.label, ink.muted)
                        Spacer(minLength: 4)
                        Text(gauge.level).fontWeight(.semibold).foregroundStyle(ink.text)
                    }
                    HStack(spacing: 3) {
                        ForEach(0..<gauge.steps, id: \.self) { step in
                            Capsule().fill(step < gauge.filled ? gauge.tone.map(Theme.color(of:)) ?? Theme.primary : ink.track).frame(height: 5)
                        }
                    }
                }
            }
        }
        .font(.caption)
    }
}

#Preview {
    List {
        ReportChartView(chart: ReportChart(preview: .columns([ChartPoint(label: "2026", value: 95, display: "95 USD bn"),
                                                              ChartPoint(label: "2027", value: 112, display: "112 USD bn", isForecast: true)])))
        ReportChartView(chart: ReportChart(preview: .bars([ChartPoint(label: "1 year", value: 18, display: "+18%"),
                                                           ChartPoint(label: "3 years", value: -6, display: "-6%")], isChange: true)))
    }
    .preferredColorScheme(.dark)
}

import FolioKit
import SwiftUI

/// The 52-week range as one line: a red dot at the low, a green dot at the high, and a white dot at the price, which is written
/// above it. The low and the high are written under their ends.
struct WeekRangeBar: View {
    let range: WeekRange
    let market: WatchlistMarket

    /// Grows with the text size, so the figures keep fitting under the line.
    @ScaledMetric(relativeTo: .caption2) private var scaledWidth: CGFloat = 132
    private let dot: CGFloat = 8

    private var width: CGFloat { min(scaledWidth, Self.maximumWidth) }
    static let maximumWidth: CGFloat = 220

    var body: some View {
        VStack(spacing: 3) {
            placed { Text(WeekRange.text(range.price, market: market)).fontWeight(.semibold).foregroundStyle(Theme.text) }
            ZStack {
                Capsule().fill(Theme.buttonBorder).frame(height: 3)
                HStack {
                    Circle().fill(Theme.negative).frame(width: dot, height: dot)
                    Spacer(minLength: 0)
                    Circle().fill(Theme.positive).frame(width: dot, height: dot)
                }
                placed { Circle().fill(Theme.text).frame(width: dot, height: dot) }
            }
            HStack(spacing: 6) {
                Text(WeekRange.text(range.low, market: market)).foregroundStyle(Theme.negative)
                Spacer(minLength: 0)
                Text(WeekRange.text(range.high, market: market)).foregroundStyle(Theme.positive)
            }
        }
        .font(.caption2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        .frame(width: width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(range.summary(market: market))
    }

    /// Puts something at the price's place on the line, without leaving the line at either end.
    private func placed(@ViewBuilder _ content: () -> some View) -> some View {
        let width = width, fraction = range.fraction
        return content()
            .alignmentGuide(.leading) { size in -(width - size.width) * fraction }
            .frame(width: width, alignment: .leading)
    }
}

#Preview {
    VStack(spacing: 24) {
        ForEach([60.0, 100, 139, 150], id: \.self) { price in
            if let range = WeekRange(quote: Quote(symbol: "AAA", price: price,
                                                  extras: ["week52Low": .number(60), "week52High": .number(140)])) {
                WeekRangeBar(range: range, market: .us)
            }
        }
    }
    .padding().background(Theme.background).preferredColorScheme(.dark)
}

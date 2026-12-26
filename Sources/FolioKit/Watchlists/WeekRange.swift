import Foundation

/// Where a stock's price sits between its 52-week low and high (the web app's `week-range.ts`).
public struct WeekRange: Equatable, Sendable {
    /// The watchlist column that draws it.
    public static let columnKey = "week52Range"

    public let low: Double
    public let high: Double
    public let price: Double

    /// Nil when the low, the high or the price is missing, or the range is empty.
    public init?(quote: Quote?) {
        guard let quote, let price = quote.price, let low = quote.extras["week52Low"]?.number,
              let high = quote.extras["week52High"]?.number, high > low else { return nil }
        self.low = low
        self.high = high
        self.price = price
    }

    /// 0 at the low, 1 at the high; a price outside the range is held at the nearest end.
    public var fraction: Double { max(0, min(1, (price - low) / (high - low))) }

    /// A price of the range as a plain number with two decimals, grouped as in the market's country.
    public static func text(_ value: Double, market: WatchlistMarket) -> String {
        value.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: market == .us ? "en_US" : "en_IN")))
    }

    /// The same facts as a sentence, for VoiceOver.
    public func summary(market: WatchlistMarket) -> String {
        "52-week range: low \(Self.text(low, market: market)), price \(Self.text(price, market: market)), "
            + "high \(Self.text(high, market: market)); \(Int((fraction * 100).rounded())) percent of the way from the low to the high"
    }
}

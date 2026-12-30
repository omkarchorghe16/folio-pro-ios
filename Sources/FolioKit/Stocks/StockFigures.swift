import Foundation

public struct StockFigure: Equatable, Identifiable, Sendable {
    public let label: String
    public let value: String
    public var id: String { label }
}

public struct StockFigureGroup: Equatable, Identifiable, Sendable {
    public let title: String
    public let figures: [StockFigure]
    public var id: String { title }
}

/// Where the price sits between a low and a high.
public struct PriceRange: Equatable, Identifiable, Sendable {
    public let label: String
    public let low: Double
    public let high: Double
    /// 0 at the low, 100 at the high.
    public let percent: Double
    public var id: String { label }
}

/// The groups and formats of the web app's stock page (`stock-view.ts`, `formatMoney`).
public enum StockFigures {
    private static let groups: [(title: String, keys: [(key: String, label: String)])] = [
        ("Trading", [("open", "Open"), ("previousClose", "Previous close"), ("dayHigh", "Day high"), ("dayLow", "Day low"),
                     ("volume", "Volume"), ("averageVolume", "Average volume")]),
        ("Valuation", [("marketCap", "Market Cap"), ("peRatio", "P/E"), ("forwardPE", "Forward P/E"), ("eps", "EPS (TTM)"),
                       ("pegRatio", "PEG ratio"), ("priceToBook", "Price / book"), ("priceToSales", "Price / sales"),
                       ("dividendYield", "Dividend yield"), ("analystTarget", "Analyst target")]),
        ("Quality and growth", [("roe", "Return on equity"), ("roa", "Return on assets"), ("grossMargin", "Gross margin"),
                                ("operatingMargin", "Operating margin"), ("profitMargin", "Profit margin"),
                                ("debtToEquity", "Debt / equity"), ("revenueGrowth", "Revenue growth"),
                                ("earningsGrowth", "Earnings growth"), ("freeCashFlow", "Free cash flow")]),
        ("Risk and trend", [("beta", "Beta (5Y monthly)"), ("rsi14", "RSI (14)"), ("movingAverage50", "50-day moving average"),
                            ("movingAverage200", "200-day moving average"), ("shortFloat", "Short float"),
                            ("nextEarnings", "Next earnings date")]),
    ]
    private static let percentKeys: Set<String> = ["dividendYield", "roe", "roa", "revenueGrowth", "earningsGrowth"]

    /// Only figures that are known; a group without any is left out.
    public static func groups(_ data: StockMarketData, market: WatchlistMarket) -> [StockFigureGroup] {
        groups.compactMap { group in
            let figures = group.keys.compactMap { key, label -> StockFigure? in
                guard let value = data.values[key] else { return nil }
                return StockFigure(label: label, value: text(value, key: key, market: market))
            }
            return figures.isEmpty ? nil : StockFigureGroup(title: group.title, figures: figures)
        }
    }

    private static let higherIsBetter: Set = ["roe", "roa", "grossMargin", "operatingMargin", "profitMargin", "revenueGrowth", "earningsGrowth"]

    /// The side with the better figure, only where that is clear; a negative debt ratio means lost equity, not little debt.
    private static func better(_ key: String, _ first: Double?, _ second: Double?) -> CompareSide? {
        guard let first, let second, first != second else { return nil }
        if higherIsBetter.contains(key) { return first > second ? .first : .second }
        return key == "debtToEquity" && first >= 0 && second >= 0 ? (first < second ? .first : .second) : nil
    }

    /// The same groups for two stocks side by side; a figure that only one has shows a dash for the other.
    static func compare(_ first: StockMarketData?, _ second: StockMarketData?, market: WatchlistMarket) -> [ComparisonGroup] {
        let known = [first, second]
        return groups.compactMap { group in
            let rows = group.keys.compactMap { key, label -> ComparisonRow? in
                let values = known.map { $0?.values[key].map { text($0, key: key, market: market) } }
                guard values.contains(where: { $0 != nil }) else { return nil }
                return ComparisonRow(label: label, first: values[0] ?? PriceFormat.missing, second: values[1] ?? PriceFormat.missing,
                                     better: better(key, first?.number(key), second?.number(key)))
            }
            return rows.isEmpty ? nil : ComparisonGroup(title: group.title, rows: rows)
        }
    }

    public static func ranges(_ data: StockMarketData) -> [PriceRange] {
        guard let price = data.number("price") else { return [] }
        return [("Today", "dayLow", "dayHigh"), ("52 weeks", "week52Low", "week52High")].compactMap { label, lowKey, highKey in
            guard let low = data.number(lowKey), let high = data.number(highKey), high > low else { return nil }
            return PriceRange(label: label, low: low, high: high, percent: max(0, min(100, (price - low) / (high - low) * 100)))
        }
    }

    private static func text(_ value: MarketValue, key: String, market: WatchlistMarket) -> String {
        guard case let .number(number) = value else { return value.text ?? PriceFormat.missing }
        if key == "marketCap" { return money(number, market: market) }
        let plain = number.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: market == .us ? "en_US" : "en_IN")))
        return percentKeys.contains(key) ? number.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "en_US"))) + "%" : plain
    }

    /// Dollars as $3.25T, $812.40B; rupees in crores with Indian grouping.
    static func money(_ amount: Double, market: WatchlistMarket) -> String {
        let sign = amount < 0 ? "-" : ""
        let size = abs(amount)
        if market == .india {
            let crores = size / 1e7
            let digits = crores >= 1000 ? 0 : 2
            return "\(sign)₹\(crores.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "en_IN")))) Cr"
        }
        let units: [(Double, String)] = [(1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")]
        let unit = units.first { size >= $0.0 }
        return "\(sign)$" + String(format: "%.2f", size / (unit?.0 ?? 1)) + (unit?.1 ?? "")
    }
}

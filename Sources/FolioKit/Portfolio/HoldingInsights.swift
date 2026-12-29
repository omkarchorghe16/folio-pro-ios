import Foundation

// The rules of the web app's Rebalance and Performance & risk tabs (`insight-calculations.ts`); change them in both places.

/// What is known about a holding besides its price, in the market's currency.
public struct HoldingFacts: Equatable, Sendable {
    public let marketCap: Double?
    /// US only.
    public let beta: Double?
    public let week52High: Double?
    public let week52Low: Double?

    public init(marketCap: Double? = nil, beta: Double? = nil, week52High: Double? = nil, week52Low: Double? = nil) {
        self.marketCap = marketCap
        self.beta = beta
        self.week52High = week52High
        self.week52Low = week52Low
    }

    init(quote: Quote) {
        func positive(_ key: String) -> Double? { quote.extras[key]?.number.flatMap { $0 > 0 ? $0 : nil } }
        self.init(marketCap: positive("marketCap"), beta: quote.extras["beta"]?.number,
                  week52High: positive("week52High"), week52Low: positive("week52Low"))
    }

    /// Where a price sits between the 52-week low (0) and high (100); nil when the range is not known.
    public func rangePercent(price: Double?) -> Double? {
        guard let price, price > 0, let high = week52High, let low = week52Low, high > low else { return nil }
        return min(100, max(0, (price - low) / (high - low) * 100))
    }
}

/// A holding with a current value. Shares are percent of the market's stocks and ETFs.
public struct ValuedHolding: Equatable, Identifiable, Sendable {
    public let row: HoldingRow
    public let types: [String]
    public let value: Double
    public let share: Double

    public var id: String { symbol }
    public var symbol: String { row.holding.symbol }
    public var profit: Double { row.profit ?? 0 }
    public var sector: String {
        let name = row.holding.sector?.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? SectorAllocation.noSector : name
    }

    /// Largest first. Holdings without a quantity or a price are left out.
    public static func list(_ rows: [HoldingRow], etfTypes: [String: [String]]) -> [ValuedHolding] {
        let total = rows.reduce(0) { $0 + ($1.currentValue ?? 0) }
        return rows.compactMap { row in
            guard let value = row.currentValue, value > 0 else { return nil }
            return ValuedHolding(row: row, types: etfTypes[row.holding.symbol] ?? [], value: value, share: value / total * 100)
        }
        .sorted { $0.value != $1.value ? $0.value > $1.value : $0.symbol < $1.symbol }
    }
}

public struct HoldingGroup: Equatable, Identifiable, Sendable {
    public let name: String
    public let value: Double
    public let share: Double
    public let symbols: [String]

    public var id: String { name }

    /// Largest first.
    public static func list(_ holdings: [ValuedHolding], by name: (ValuedHolding) -> String) -> [HoldingGroup] {
        Dictionary(grouping: holdings, by: name).map { name, members in
            HoldingGroup(name: name, value: members.reduce(0) { $0 + $1.value }, share: members.reduce(0) { $0 + $1.share },
                         symbols: members.map(\.symbol))
        }
        .sorted { $0.value != $1.value ? $0.value > $1.value : $0.name < $1.name }
    }
}

/// What a holding depends on, such as chips or banks.
public enum HoldingTheme {
    private struct Theme: Sendable {
        let name: String
        let words: String
        var isTechnology = false
    }

    private static let wideTechnology = "Software and internet"

    /// The first match wins, so the narrow themes come before the wide ones.
    private static let all: [Theme] = [
        Theme(name: "Chips and memory", words: "semi.?con|semi chip|\\bchips?\\b|\\bmemory\\b", isTechnology: true),
        Theme(name: "AI, robotics and quantum", words: "robot|quantum|artificial intelligence|\\bAI\\b", isTechnology: true),
        Theme(name: "Nuclear and energy", words: "nuclear|uranium|energy|\\boil\\b|power|utilit"),
        Theme(name: "Defence and aerospace", words: "defen[cs]e|aerospace"),
        Theme(name: "Health and biotech", words: "bio.?tech|health|pharma|medical"),
        Theme(name: "Metals and commodities", words: "\\bgold\\b|silver|commodit|metals?\\b|basic materials|mining"),
        Theme(name: "Banks and finance", words: "bank|financ|insurance|fintech"),
        Theme(name: "Transport and travel", words: "rail|transport|travel|airline"),
        Theme(name: wideTechnology, words: "technolog|software|cloud|internet|cyber|communication|\\bIT\\b", isTechnology: true),
        Theme(name: "Consumer", words: "consumer|retail|fmcg"),
        Theme(name: "Property", words: "real estate|realty|reit"),
        Theme(name: "Broad market", words: "s&p 500|total .*market|nifty|sensex|nasdaq 100|(large|mid|small) cap"),
    ]

    /// Read from the sector first, then the ETF types, then the name.
    public static func name(sector: String, types: [String], holding: String) -> String {
        let found = [sector, types.joined(separator: ", "), holding].compactMap { text in all.first { text.matches($0.words) } }
        // "Technology" says little, so a narrower technology theme further on is the better answer.
        let narrow = found.first?.name == wideTechnology ? found.first { $0.isTechnology && $0.name != wideTechnology } : nil
        return (narrow ?? found.first)?.name ?? "Other"
    }

    public static func groups(_ holdings: [ValuedHolding]) -> [HoldingGroup] {
        HoldingGroup.list(holdings) { name(sector: $0.sector, types: $0.types, holding: $0.row.holding.name) }
    }

    /// The technology themes tend to rise and fall together, so their sum matters more than each of them.
    public static func technologyShare(_ themes: [HoldingGroup]) -> Double {
        let names = Set(all.filter(\.isTechnology).map(\.name))
        return themes.filter { names.contains($0.name) }.reduce(0) { $0 + $1.share }
    }
}

/// The beta of the whole, each holding counted by its value.
public struct MarketRisk: Equatable, Sendable {
    /// A beta beyond this comes from too little price history, as with a new ETF.
    private static let limit = 5.0

    /// Nil when no holding has a usable beta.
    public let beta: Double?
    /// Percent of the value the beta covers.
    public let covered: Double
    public let leftOut: [String]

    public init(_ holdings: [ValuedHolding], facts: [String: HoldingFacts]) {
        func beta(_ holding: ValuedHolding) -> Double? { facts[holding.symbol]?.beta.flatMap { abs($0) <= Self.limit ? $0 : nil } }
        let usable = holdings.compactMap { holding in beta(holding).map { (beta: $0, share: holding.share) } }
        covered = usable.reduce(0) { $0 + $1.share }
        self.beta = covered > 0 ? usable.reduce(0) { $0 + $1.beta * $1.share } / covered : nil
        leftOut = holdings.filter { beta($0) == nil }.map(\.symbol)
    }
}

/// A holding or sector above the limit the person set.
public struct LimitExcess: Equatable, Identifiable, Sendable {
    public let name: String
    public let isSector: Bool
    public let share: Double
    /// The money above the limit.
    public let amount: Double

    public var id: String { "\(isSector) \(name)" }

    public static func list(_ holdings: [ValuedHolding], plan: PortfolioPlan) -> [LimitExcess] {
        func excess(_ name: String, _ isSector: Bool, _ share: Double, _ value: Double, _ limit: Double) -> LimitExcess? {
            share > limit ? LimitExcess(name: name, isSector: isSector, share: share, amount: value * (1 - limit / share)) : nil
        }
        return holdings.compactMap { excess($0.symbol, false, $0.share, $0.value, plan.maxHolding) }
            + HoldingGroup.list(holdings, by: \.sector).compactMap { excess($0.name, true, $0.share, $0.value, plan.maxSector) }
    }
}

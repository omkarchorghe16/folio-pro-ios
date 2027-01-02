import Foundation

/// `none` is for what holds no companies, such as gold or bonds.
public enum SizeGroup: String, CaseIterable, Codable, Identifiable, Sendable {
    case large = "LARGE", mid = "MID", small = "SMALL", none = "NONE"

    public var id: String { rawValue }
    /// The sizes a person can aim for.
    public static let companies: [SizeGroup] = [.large, .mid, .small]

    public var name: String {
        switch self {
        case .large: "Large cap"
        case .mid: "Mid cap"
        case .small: "Small cap"
        case .none: "Not companies"
        }
    }

    /// The size of a company from its market value in the market's currency. The limits are those of the web app
    /// (`size-allocation-calculations.ts`): the usual $10B and $2B, and AMFI's cut-offs of June 2026 for India. Change them in both.
    public static func company(_ marketValue: Double, market: WatchlistMarket) -> SizeGroup {
        let limits: (large: Double, mid: Double) = market == .us ? (10e9, 2e9) : (1.06e12, 3.36e11)
        return marketValue >= limits.large ? .large : (marketValue >= limits.mid ? .mid : .small)
    }

    public static func limitsText(_ market: WatchlistMarket) -> String {
        market == .us ? "Large: from 10 billion dollars. Mid: from 2 billion. Small: below."
            : "Large: from about ₹1.06 lakh crore. Mid: from about ₹33,600 crore. Small: below (AMFI, June 2026)."
    }

    private static let noCompanies = "^(gold$|silver$|broad commodities|oil & natural gas \\(|agriculture \\(|bitcoin|ethereum|currency$|liquid|"
        + "government bonds|target maturity|t-bills|us aggregate bonds|tips|municipal|mortgage)|treasury|corporate$|junk|floating rate|em bonds"

    /// The size of an ETF from its types, or nil when they do not tell. The market value the providers give for an ETF is the size
    /// of the fund, not of the companies in it, so it is never used.
    public static func etf(types: [String]) -> SizeGroup? {
        func has(_ pattern: String) -> Bool { types.contains { $0.matches(pattern) } }
        if has(noCompanies) { return SizeGroup.none }
        let sizes: [SizeGroup] = [
            has("large cap|s&p 500|nasdaq 100|nifty 50|sensex|next 50") ? .large : nil,
            has("mid cap") ? .mid : nil,
            has("small cap|micro cap") ? .small : nil,
        ].compactMap { $0 }
        return sizes.count == 1 ? sizes[0] : nil
    }
}

extension String {
    /// Whether the pattern occurs in the text, whatever the case of the letters.
    func matches(_ pattern: String) -> Bool { range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
}

public struct SizedHolding: Equatable, Identifiable, Sendable {
    public let symbol: String
    public let amount: Double
    public let share: Double
    /// The size cannot be worked out, so the person picks it.
    public let needsPick: Bool

    public var id: String { symbol }
}

public struct SizeSlice: Equatable, Identifiable, Sendable {
    /// Nil while the size is not known.
    public let size: SizeGroup?
    public let amount: Double
    /// Percent of the market's total.
    public let share: Double
    /// Largest first.
    public let holdings: [SizedHolding]

    public var id: String { size?.rawValue ?? "UNKNOWN" }
    public var name: String { size?.name ?? "Size not set" }
}

/// One market's stocks and ETFs by the size of the companies: large, mid and small always, the others when they hold something.
public struct SizeAllocation: Equatable, Sendable {
    public let total: Double
    public let slices: [SizeSlice]
    public let leftOut: [String]

    public init(market: WatchlistMarket, rows: [HoldingRow], basis: AllocationBasis, facts: [String: HoldingFacts],
                etfTypes: [String: [String]], picks: [String: SizeGroup]) {
        func amount(_ row: HoldingRow) -> Double? { basis == .invested ? row.invested : row.currentValue }
        let total = rows.reduce(0) { $0 + (amount($1) ?? 0) }
        func share(_ value: Double) -> Double { total == 0 ? 0 : value / total * 100 }
        let sized = rows.compactMap { row -> (size: SizeGroup?, holding: SizedHolding)? in
            guard let amount = amount(row) else { return nil }
            let symbol = row.holding.symbol
            let known = row.holding.assetType == "ETF" ? SizeGroup.etf(types: etfTypes[symbol] ?? [])
                : facts[symbol]?.marketCap.map { SizeGroup.company($0, market: market) }
            return (known ?? picks[symbol], SizedHolding(symbol: symbol, amount: amount, share: share(amount), needsPick: known == nil))
        }
        let groups: [SizeGroup?] = SizeGroup.allCases + [nil]
        slices = groups.compactMap { size in
            let found: [SizedHolding] = sized.filter { $0.size == size }.map(\.holding)
            let holdings = found.sorted { (first: SizedHolding, second: SizedHolding) -> Bool in
                first.amount != second.amount ? first.amount > second.amount : first.symbol < second.symbol
            }
            guard !holdings.isEmpty || size.map(SizeGroup.companies.contains) == true else { return nil }
            let sum = holdings.reduce(0) { $0 + $1.amount }
            return SizeSlice(size: size, amount: sum, share: share(sum), holdings: holdings)
        }
        self.total = total
        leftOut = rows.filter { amount($0) == nil }.map(\.holding.symbol)
    }

    public var unknownShare: Double { slices.first { $0.size == nil }?.share ?? 0 }
}

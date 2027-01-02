import Foundation

/// Everything shown about one fund.
public struct FundDetail: Decodable, Equatable, Sendable {
    public struct House: Decodable, Equatable, Sendable { public let name: String? }
    public struct Category: Decodable, Equatable, Sendable {
        /// A stable name such as equity-flexi-cap.
        public let key: String?
        /// Equity, Debt, Hybrid, Commodities or Other.
        public let group: String?
        public let name: String?
        public let taxImpact: String?
    }
    /// The fund itself is its Direct plan; the Regular one has its own NAV, cost and returns.
    public struct Plan: Decodable, Equatable, Sendable {
        public let planType: String?
        public let nav: Double?
        public let navDate: String?
        public let expenseRatio, return1y, return3y: Double?
    }
    public struct Manager: Decodable, Equatable, Sendable { public let name: String; public let since: String? }
    public struct Holding: Decodable, Equatable, Sendable {
        public let companyName: String
        public let sectorName: String?
        /// Equity, a bond, a future and so on.
        public let instrumentName: String?
        public let weightPercent: Double?
    }
    public struct Share: Decodable, Equatable, Sendable { public let name: String; public let percent: Double }
    public struct Returns: Decodable, Equatable, Sendable {
        public var return1m, return6m, return1y, return3y, return5y, return10y, sinceLaunch: Double?
        public var categoryReturn1y, categoryReturn3y, categoryReturn5y: Double?
        public var sharpeRatio, alpha, beta, standardDeviation: Double?
    }

    public let name: String
    /// The fund's page name on Groww, and its official id: what websites know it by.
    public let slug, isin: String?
    public let amc: House?
    public let category: Category?
    public let nav: Double?
    public let navDate: String?
    public let aumCrore: Double?
    public let expenseRatio: Double?
    public let benchmarkName: String?
    public let risk: String?
    public let launchDate: String?
    public let exitLoad: String?
    public let minSip: Double?
    public let minLumpsum: Double?
    public let lockIn: String?
    public let description: String?
    public let returns: Returns?
    public let managers: [Manager]?
    public let plans: [Plan]?
    public let holdings: [Holding]?
    public let sectorAllocation: [Share]?
    public let assetAllocation: [Share]?

    public var sections: [FundSection] {
        func percent(_ value: Double?) -> String? {
            value.map { String(format: "%.2f%%", $0) }
        }
        func rupees(_ value: Double?) -> String? {
            value.map { "₹" + $0.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_IN"))) }
        }
        func rows(_ values: [(String, String?)]) -> [StockFigure] {
            values.compactMap { label, value in
                value.flatMap { $0.isEmpty ? nil : StockFigure(label: label, value: $0) }
            }
        }
        let facts = rows([
            ("NAV", rupees(nav).map { $0 + (navDate.map { " (\($0))" } ?? "") }),
            ("Fund size", aumCrore.map { StockFigures.money($0 * 1e7, market: .india) }),
            ("Expense ratio", percent(expenseRatio)), ("Risk", risk), ("Benchmark", benchmarkName),
            ("Launched", launchDate), ("Minimum SIP", rupees(minSip)), ("Minimum lump sum", rupees(minLumpsum)),
            ("Lock-in", lockIn), ("Exit load", exitLoad), ("Fund house", amc?.name), ("Tax", category?.taxImpact),
        ])
        let performance = rows([
            ("1 month", percent(returns?.return1m)), ("6 months", percent(returns?.return6m)),
            ("1 year", percent(returns?.return1y)), ("3 years", percent(returns?.return3y)),
            ("5 years", percent(returns?.return5y)), ("10 years", percent(returns?.return10y)),
            ("Since launch", percent(returns?.sinceLaunch)),
            ("Category, 1 year", percent(returns?.categoryReturn1y)), ("Category, 3 years", percent(returns?.categoryReturn3y)),
            ("Category, 5 years", percent(returns?.categoryReturn5y)),
            ("Sharpe ratio", returns?.sharpeRatio.map { String(format: "%.2f", $0) }),
            ("Alpha", returns?.alpha.map { String(format: "%.2f", $0) }),
            ("Beta", returns?.beta.map { String(format: "%.2f", $0) }),
            ("Standard deviation", percent(returns?.standardDeviation)),
        ])
        // A company can be held in several instruments, so the labels are numbered to stay unique.
        let top = (holdings ?? []).prefix(15).enumerated().map { index, holding in
            StockFigure(label: "\(index + 1). \(holding.companyName)", value: percent(holding.weightPercent) ?? PriceFormat.missing)
        }
        return [
            FundSection(title: "Returns", figures: performance),
            FundSection(title: "Facts", figures: facts),
            FundSection(title: "Top holdings", figures: top),
            FundSection(title: "Sectors", figures: (sectorAllocation ?? []).map { StockFigure(label: $0.name, value: percent($0.percent) ?? "") }),
            FundSection(title: "Assets", figures: (assetAllocation ?? []).map { StockFigure(label: $0.name, value: percent($0.percent) ?? "") }),
            FundSection(title: "Managers", figures: (managers ?? []).enumerated().map { index, manager in
                StockFigure(label: "\(index + 1). \(manager.name)", value: manager.since.map { "since \($0)" } ?? "")
            }),
        ].filter { !$0.figures.isEmpty }
    }
}

public struct FundSection: Equatable, Identifiable, Sendable {
    public let title: String
    public let figures: [StockFigure]
    public var id: String { title }
}

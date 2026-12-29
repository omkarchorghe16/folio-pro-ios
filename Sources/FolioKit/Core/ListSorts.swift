import Foundation

/// Orders a list by a figure; rows without the figure come last, and equal ones keep their place.
func sortedByFigure<Element>(_ items: [Element], ascending: Bool, _ figure: (Element) -> Double?) -> [Element] {
    let numbered = items.enumerated().map { (offset: $0.offset, item: $0.element, value: figure($0.element)) }
    return numbered.sorted { left, right in
        switch (left.value, right.value) {
        case let (a?, b?) where a != b: ascending ? a < b : a > b
        case (_?, nil): true
        case (nil, _?): false
        default: left.offset < right.offset
        }
    }.map(\.item)
}

/// The order of the ETFs of a type.
public enum EtfSort: String, CaseIterable, Identifiable, Sendable {
    case own = "My order", gain = "Biggest gain today", fall = "Biggest fall today", symbol = "Symbol"
    public var id: String { rawValue }

    public func arrange(_ etfs: [Etf], quotes: [String: Quote]) -> [Etf] {
        switch self {
        case .own: etfs
        case .gain: sortedByFigure(etfs, ascending: false) { quotes[$0.symbol]?.changePercent }
        case .fall: sortedByFigure(etfs, ascending: true) { quotes[$0.symbol]?.changePercent }
        case .symbol: etfs.sorted { $0.symbol < $1.symbol }
        }
    }
}

/// The order of the stocks a screen found.
public enum ScreenerSort: String, CaseIterable, Identifiable, Sendable {
    case found = "As found", pe = "Lowest P/E", roe = "Highest ROE", debt = "Lowest debt", dividend = "Highest dividend"
    public var id: String { rawValue }

    public func arrange(_ stocks: [ScreenerStock]) -> [ScreenerStock] {
        switch self {
        case .found: stocks
        // A loss has no useful P/E.
        case .pe: sortedByFigure(stocks, ascending: true) { $0.peRatio.flatMap { $0 > 0 ? $0 : nil } }
        case .roe: sortedByFigure(stocks, ascending: false, \.roePercent)
        case .debt: sortedByFigure(stocks, ascending: true, \.debtToEquity)
        case .dividend: sortedByFigure(stocks, ascending: false, \.dividendYield)
        }
    }
}

/// The order of the IPOs of a status.
public enum IpoSort: String, CaseIterable, Identifiable, Sendable {
    case own = "My order", size = "Largest offer", subscription = "Most subscribed", name = "Name"
    public var id: String { rawValue }

    /// The US calendar has no subscription figures.
    public static func choices(_ market: WatchlistMarket) -> [IpoSort] { market == .us ? [.own, .size, .name] : allCases }

    func arrange(_ items: [IpoListing]) -> [IpoListing] {
        switch self {
        case .own: items
        case .size: sortedByFigure(items, ascending: false, \.offerSize)
        case .subscription: sortedByFigure(items, ascending: false, \.subscription)
        case .name: items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }
}

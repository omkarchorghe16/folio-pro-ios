import Foundation
import Observation

/// A stock the user can open.
public struct StockRef: Hashable, Identifiable, Sendable {
    public let market: WatchlistMarket
    public let symbol: String
    public let name: String

    public var id: String { "\(market.rawValue):\(symbol)" }

    public init(market: WatchlistMarket, symbol: String, name: String) {
        self.market = market
        self.symbol = symbol
        self.name = name
    }

    /// A directory name without its share class text, such as "NVIDIA Corporation - Common Stock".
    static func companyName(_ name: String) -> String {
        name.components(separatedBy: " - ")[0].trimmingCharacters(in: .whitespaces)
    }
}

/// The Search tab: US and NSE stocks by ticker or company name, ETFs left out (as the web app's search).
@MainActor @Observable
public final class StockSearchViewModel {
    public var query = ""
    public private(set) var matches: [StockRef] = []
    public private(set) var note: String?
    public private(set) var isSearching = false

    private let symbols: any SymbolSearchServicing

    public init(symbols: any SymbolSearchServicing) {
        self.symbols = symbols
    }

    /// Call after `query` changes; an answer for an older query is dropped.
    public func search() async {
        let asked = query.trimmingCharacters(in: .whitespaces)
        guard !asked.isEmpty else {
            matches = []
            note = nil
            isSearching = false
            return
        }
        isSearching = true
        async let us = find(.us, asked)
        async let india = find(.india, asked)
        let (usFound, indiaFound) = await (us, india)
        guard asked == query.trimmingCharacters(in: .whitespaces), !Task.isCancelled else { return }
        isSearching = false
        matches = Self.ranked(asked, (usFound ?? []) + (indiaFound ?? []))
        let failed = [usFound == nil ? "US" : nil, indiaFound == nil ? "India" : nil].compactMap { $0 }
        if !failed.isEmpty {
            note = "\(failed.joined(separator: " and ")) symbols could not be searched."
        } else {
            note = matches.isEmpty ? "No stock matches “\(asked)”." : nil
        }
    }

    /// Nil when the market's list could not be searched.
    private func find(_ market: WatchlistMarket, _ query: String) async -> [StockRef]? {
        (try? await symbols.search(market: market, query: query, type: "EQUITY"))?
            .map { StockRef(market: market, symbol: $0.symbol, name: StockRef.companyName($0.name)) }
    }

    /// Exact tickers first, then tickers and names that start with the text.
    nonisolated static func ranked(_ query: String, _ matches: [StockRef], limit: Int = 12) -> [StockRef] {
        let text = query.uppercased()
        func rank(_ match: StockRef) -> Int {
            if match.symbol.uppercased() == text { return 0 }
            if match.symbol.uppercased().hasPrefix(text) { return 1 }
            return match.name.uppercased().hasPrefix(text) ? 2 : 3
        }
        return matches.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .prefix(limit).map(\.element)
    }
}

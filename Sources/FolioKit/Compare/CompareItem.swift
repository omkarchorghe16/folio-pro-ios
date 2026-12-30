import Foundation
import Observation

/// What can be compared; both sides are always of the same kind.
public enum CompareKind: String, CaseIterable, Identifiable, Sendable {
    case stocks, etfs, funds, crypto

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .stocks: "Stocks"
        case .etfs: "ETFs"
        case .funds: "Funds"
        case .crypto: "Crypto"
        }
    }
    /// One of them, for buttons and messages.
    public var noun: String {
        switch self {
        case .stocks: "stock"
        case .etfs: "ETF"
        case .funds: "fund"
        case .crypto: "coin"
        }
    }
    /// What both sides must be: "US stocks", "India ETFs"; coins have no country.
    public func allowed(in market: WatchlistMarket) -> String {
        switch self {
        case .stocks: "\(market.title) stocks"
        case .etfs: "\(market.title) ETFs"
        case .funds: "India mutual funds"
        case .crypto: "coins"
        }
    }
    /// Funds are Indian and coins have no country.
    public var hasMarkets: Bool { self == .stocks || self == .etfs }
    /// Coins have no saved prices or figures, only an analysis.
    public var hasFigures: Bool { self != .crypto }
    /// The admin's switch of the kind's own page; stocks have several pages and are always there.
    public var pageKey: String? {
        switch self {
        case .stocks: nil
        case .etfs: "etfs"
        case .funds: "mutual-funds"
        case .crypto: "crypto"
        }
    }
}

/// One stock, ETF, fund or coin to compare.
public struct CompareItem: Hashable, Identifiable, Sendable {
    public let subject: AnalysisSubject
    /// The ticker, or the name of a fund.
    public let title: String
    public let detail: String
    public var id: AnalysisSubject { subject }

    public static func stock(_ stock: StockRef) -> CompareItem {
        CompareItem(subject: .stock(stock), title: stock.symbol, detail: stock.name)
    }
    public static func etf(_ etf: StockRef) -> CompareItem {
        CompareItem(subject: .etf(etf, types: []), title: etf.symbol, detail: etf.name)
    }
    public static func fund(_ fund: FundRow) -> CompareItem {
        CompareItem(subject: .fund(code: fund.schemeCode, name: fund.name), title: fund.name, detail: fund.categoryName ?? "")
    }
    public static func coin(_ coin: CryptoCoin) -> CompareItem {
        CompareItem(subject: .coin(name: coin.title, symbol: coin.symbol), title: coin.symbol, detail: coin.title)
    }

    /// Only like is compared with like.
    func fits(_ kind: CompareKind, _ market: WatchlistMarket) -> Bool {
        switch (subject, kind) {
        case let (.stock(stock), .stocks), let (.etf(stock, _), .etfs): stock.market == market
        case (.fund, .funds), (.coin, .crypto): true
        default: false
        }
    }

    /// The stock or ETF with a page of its own.
    public var stock: StockRef? {
        switch subject {
        case let .stock(stock), let .etf(stock, _): stock
        default: nil
        }
    }
}

/// The services a comparison reads from.
public struct CompareServices: Sendable {
    let symbols: any SymbolSearchServicing
    let stocks: any StockDataServicing
    let funds: any MutualFundServicing
    let coins: any CryptoCatalogServicing
    let analyses: any AnalysisServicing

    public init(symbols: any SymbolSearchServicing, stocks: any StockDataServicing, funds: any MutualFundServicing,
                coins: any CryptoCatalogServicing, analyses: any AnalysisServicing) {
        self.symbols = symbols
        self.stocks = stocks
        self.funds = funds
        self.coins = coins
        self.analyses = analyses
    }

    /// Items of one kind and market that match the text. Coins are the person's own, so all of them show before anything is typed.
    func search(_ kind: CompareKind, market: WatchlistMarket, text: String) async throws -> [CompareItem] {
        switch kind {
        case .stocks, .etfs:
            guard !text.isEmpty else { return [] }
            let found = try await symbols.search(market: market, query: text, type: kind == .etfs ? "ETF" : "EQUITY")
                .map { StockRef(market: market, symbol: $0.symbol, name: StockRef.companyName($0.name)) }
            return StockSearchViewModel.ranked(text, found).map(kind == .etfs ? CompareItem.etf : CompareItem.stock)
        case .funds:
            guard !text.isEmpty else { return [] }
            return try await funds.funds(category: nil, query: text, codes: [], sort: .size, page: 0).funds.map(CompareItem.fund)
        case .crypto:
            return try await coins.catalog().coins.map(CompareItem.coin).filter {
                text.isEmpty || $0.title.localizedCaseInsensitiveContains(text) || $0.detail.localizedCaseInsensitiveContains(text)
            }
        }
    }
}

extension AppEnvironmentModel {
    /// Nil without a backend address.
    public func makeCompareServices() -> CompareServices? {
        guard let symbols = makeSymbolSearchService(), let stocks = makeStockDataService(), let funds = makeMutualFundService(),
              let coins = makeCryptoCatalogService(), let analyses = makeAnalysisService() else { return nil }
        return CompareServices(symbols: symbols, stocks: stocks, funds: funds, coins: coins, analyses: analyses)
    }
}

/// The search of one side: only items of the chosen kind and market, without the one on the other side.
@MainActor @Observable
public final class CompareSearchModel {
    public var query = ""
    public private(set) var matches: [CompareItem] = []
    public private(set) var note: String?
    public private(set) var isSearching = false
    public let kind: CompareKind
    public let market: WatchlistMarket
    private let excluded: CompareItem?
    private let services: CompareServices

    public init(kind: CompareKind, market: WatchlistMarket, excluded: CompareItem?, services: CompareServices) {
        self.kind = kind
        self.market = market
        self.excluded = excluded
        self.services = services
    }

    /// Call after `query` changes; an answer for an older text is dropped.
    public func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        isSearching = true
        let answer: Result<[CompareItem], any Error>
        do { answer = .success(try await services.search(kind, market: market, text: text)) } catch { answer = .failure(error) }
        guard text == query.trimmingCharacters(in: .whitespaces), !Task.isCancelled else { return }
        isSearching = false
        switch answer {
        case let .success(found):
            matches = found.filter { $0 != excluded }
            note = !matches.isEmpty ? nil : !text.isEmpty ? "No match for “\(text)”. Only \(kind.allowed(in: market)) are listed here."
                : kind == .crypto ? "Add coins under Research, Crypto first." : nil
        case let .failure(error):
            matches = []
            note = (error as? APIError)?.userMessage ?? error.localizedDescription
        }
    }
}

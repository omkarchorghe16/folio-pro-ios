import Foundation
import Observation

/// One stock: its market values and the watchlists that hold it. The values are asked again while the backend
/// refreshes them.
@MainActor @Observable
public final class StockPageViewModel {
    public enum State: Equatable, Sendable {
        case loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .loading
    public private(set) var data: StockMarketData?
    /// The market's watchlists; nil when they could not be loaded.
    public private(set) var lists: [Watchlist]?
    public private(set) var isAdding = false
    public private(set) var addError: String?
    public private(set) var isRefreshing = false

    private var holding: [Watchlist] { lists?.filter { $0.holds(stock.symbol) } ?? [] }
    /// Names of the lists holding the stock; nil when the lists could not be loaded.
    public var watchlistNames: [String]? { lists == nil ? nil : holding.map(\.name) }
    private var savedName: String? {
        holding.first?.items.first {
            WatchlistSymbol.normalized($0.symbol, market: stock.market) == stock.symbol
        }?.name
    }

    public let stock: StockRef
    private let stockData: any StockDataServicing
    private let watchlists: any WatchlistsServicing
    private let repollDelay: Duration

    public init(stock: StockRef, stockData: any StockDataServicing, watchlists: any WatchlistsServicing,
                repollDelay: Duration = .seconds(3)) {
        self.stock = stock
        self.stockData = stockData
        self.watchlists = watchlists
        self.repollDelay = repollDelay
    }

    public var name: String {
        let feed = data?.text("companyName")
        // In India only a Tapetide name replaces a saved one, as in the web app.
        if let feed, stock.market == .us || data?.nameSource == "Tapetide" || savedName == nil { return feed }
        return savedName ?? (stock.name.isEmpty ? stock.symbol : stock.name)
    }

    private var isFund: Bool { data?.text("etf") == "Yes" || data?.text("assetType")?.uppercased() == "ETF" }

    /// The feed marks funds, which have their own kind of analysis.
    public var analysisSubject: AnalysisSubject {
        let ref = StockRef(market: stock.market, symbol: stock.symbol, name: name)
        return isFund ? .etf(ref, types: []) : .stock(ref)
    }

    /// The stock as the portfolio form picks it.
    public var symbolMatch: SymbolMatch {
        if case .etf = analysisSubject { return SymbolMatch(symbol: stock.symbol, name: name, assetType: "ETF") }
        return SymbolMatch(symbol: stock.symbol, name: name)
    }

    public var currency: String { stock.market == .us ? "USD" : "INR" }
    public var figureGroups: [StockFigureGroup] { data.map { StockFigures.groups($0, market: stock.market) } ?? [] }
    public var ranges: [PriceRange] { data.map(StockFigures.ranges) ?? [] }
    public var researchLinks: [ResearchLink] {
        ResearchLinks.links(market: stock.market, symbol: stock.symbol, name: name, exchange: data?.text("exchange"), isEtf: isFund)
    }

    public func load() async {
        if data == nil { state = .loading }
        async let lists: Void = loadWatchlists()
        await loadData()
        await lists
    }

    private func loadData() async {
        do {
            for attempt in 0...3 {
                let answer = try await stockData.data(market: stock.market, symbol: stock.symbol)
                try Task.checkCancellation()
                if let fresh = answer.data { data = fresh }
                state = .loaded
                isRefreshing = answer.isRefreshing && attempt < 3
                if !isRefreshing { break }
                try await Task.sleep(for: repollDelay)
            }
        } catch is CancellationError {
            isRefreshing = false
        } catch {
            isRefreshing = false
            if data == nil { state = .failed((error as? APIError)?.userMessage ?? error.localizedDescription) }
        }
    }

    private func loadWatchlists() async {
        lists = try? await watchlists.watchlists(market: stock.market)
    }

    /// Saves the stock to a list that does not have it yet.
    public func add(to list: Watchlist) async {
        guard !isAdding, !list.holds(stock.symbol) else { return }
        isAdding = true
        defer { isAdding = false }
        addError = nil
        do {
            _ = try await watchlists.add(symbol: stock.symbol, name: name, to: list)
            await loadWatchlists()
        } catch {
            addError = "Not added to \(list.name). " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }
}

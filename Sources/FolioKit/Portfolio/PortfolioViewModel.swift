import Foundation
import Observation

/// The Portfolio screen: totals and allocation of one market, plus the stock holdings with live prices.
@MainActor @Observable
public final class PortfolioViewModel {
    public enum State: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var market: WatchlistMarket
    public private(set) var summary: PortfolioSummary?
    public private(set) var holdings: [StockHolding] = []
    public private(set) var quotes: [String: Quote] = [:]
    public private(set) var isUpdatingPrices = false
    public private(set) var priceError: String?

    private var loadCount = 0
    private var priceTask: Task<Void, Never>?
    private let service: any PortfolioServicing
    private let marketData: any MarketDataServicing
    private let repollDelay: Duration

    public init(service: any PortfolioServicing, marketData: any MarketDataServicing = DemoMarketDataService(),
                market: WatchlistMarket = .us, repollDelay: Duration = .seconds(3)) {
        self.service = service
        self.marketData = marketData
        self.market = market
        self.repollDelay = repollDelay
    }

    /// Holdings joined with their prices, largest value first; those without a value follow by symbol.
    public var rows: [HoldingRow] {
        holdings.map { HoldingRow(holding: $0, quote: quotes[$0.symbol.uppercased()]) }.sorted { left, right in
            switch (left.currentValue, right.currentValue) {
            case let (l?, r?): l != r ? l > r : left.holding.symbol < right.holding.symbol
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): left.holding.symbol < right.holding.symbol
            }
        }
    }

    public var holdingTotals: HoldingTotals? { HoldingTotals(rows: rows) }
    public var currency: String { summary?.currency ?? (market == .us ? "USD" : "INR") }
    public var isEmpty: Bool { state == .loaded && (summary?.isEmpty ?? true) && holdings.isEmpty }

    public func select(market newMarket: WatchlistMarket) async {
        guard newMarket != market else { return }
        priceTask?.cancel()
        market = newMarket
        summary = nil
        holdings = []
        quotes = [:]
        priceError = nil
        isUpdatingPrices = false
        await load()
    }

    public func load() async {
        loadCount += 1
        let thisLoad = loadCount
        let loadedMarket = market
        if summary == nil && holdings.isEmpty { state = .loading }
        do {
            async let newSummary = service.summary(market: loadedMarket)
            async let newHoldings = service.holdings(market: loadedMarket)
            let (loadedSummary, loadedHoldings) = try await (newSummary, newHoldings)
            guard thisLoad == loadCount else { return }
            summary = loadedSummary
            holdings = loadedHoldings
            state = .loaded
            refreshPrices()
        } catch is CancellationError {
            if thisLoad == loadCount { state = summary == nil ? .idle : .loaded }
        } catch {
            guard thisLoad == loadCount else { return }
            state = .failed((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }

    public func refreshPrices() {
        priceTask?.cancel()
        let symbols = holdings.map(\.symbol)
        guard !symbols.isEmpty else {
            isUpdatingPrices = false
            return
        }
        let market = market
        isUpdatingPrices = true
        priceError = nil
        priceTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await QuotePolling.poll(service: self.marketData, market: market, symbols: symbols, repollDelay: self.repollDelay) { batch in
                    guard market == self.market else { return }
                    for quote in batch.quotes { self.quotes[quote.symbol.uppercased()] = quote }
                }
            } catch is CancellationError {
                return
            } catch {
                self.priceError = "Prices could not be loaded. " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
            }
            if !Task.isCancelled { self.isUpdatingPrices = false }
        }
    }

    public func waitForPrices() async { await priceTask?.value }
}

/// Both markets at once, for the Overview and for switching between them without waiting again.
@MainActor @Observable
public final class PortfolioOverviewModel {
    public let us: PortfolioViewModel
    public let india: PortfolioViewModel

    public init(service: any PortfolioServicing, marketData: any MarketDataServicing, repollDelay: Duration = .seconds(3)) {
        us = PortfolioViewModel(service: service, marketData: marketData, market: .us, repollDelay: repollDelay)
        india = PortfolioViewModel(service: service, marketData: marketData, market: .india, repollDelay: repollDelay)
    }

    public var markets: [PortfolioViewModel] { [us, india] }

    public func model(for market: WatchlistMarket) -> PortfolioViewModel { market == .us ? us : india }

    public func load() async {
        async let loadedUS: Void = us.load()
        async let loadedIndia: Void = india.load()
        _ = await (loadedUS, loadedIndia)
    }
}

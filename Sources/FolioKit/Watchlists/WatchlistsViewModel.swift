import Foundation
import Observation

@MainActor @Observable
public final class WatchlistsViewModel {
    public enum State: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var market: WatchlistMarket
    public private(set) var lists: [Watchlist] = []
    /// The list being shown; the first one until the user picks another.
    public private(set) var selectedID: Int?

    /// Prices by upper-case symbol, for the list being shown.
    public private(set) var quotes: [String: Quote] = [:]
    /// A price update is running or the backend is still refreshing some symbols.
    public private(set) var isUpdatingPrices = false
    /// Set when prices could not be loaded; the stocks stay visible without prices.
    public private(set) var priceError: String?

    private var loadCount = 0
    private var priceTask: Task<Void, Never>?
    private let service: any WatchlistsServicing
    private let marketData: any MarketDataServicing
    private let repollDelay: Duration
    private let maxRepolls = 3

    public init(service: any WatchlistsServicing, marketData: any MarketDataServicing = DemoMarketDataService(),
                market: WatchlistMarket = .us, repollDelay: Duration = .seconds(3)) {
        self.service = service
        self.marketData = marketData
        self.market = market
        self.repollDelay = repollDelay
    }

    public func quote(for item: WatchlistItem) -> Quote? { quotes[item.symbol.uppercased()] }

    public var selected: Watchlist? { lists.first { $0.id == selectedID } ?? lists.first }
    public var isEmpty: Bool { state == .loaded && lists.isEmpty }

    public func select(list: Watchlist) {
        guard list.id != selectedID else { return }
        selectedID = list.id
        refreshPrices()
    }

    public func select(market newMarket: WatchlistMarket) async {
        guard newMarket != market else { return }
        market = newMarket
        priceTask?.cancel()
        lists = []
        quotes = [:]
        selectedID = nil
        await load()
    }

    public func load() async {
        loadCount += 1
        let thisLoad = loadCount
        if lists.isEmpty { state = .loading }
        do {
            let loaded = Watchlist.arranged(try await service.watchlists(market: market))
            guard thisLoad == loadCount else { return }
            lists = loaded
            if !loaded.contains(where: { $0.id == selectedID }) { selectedID = loaded.first?.id }
            state = .loaded
            refreshPrices()
        } catch is CancellationError {
            if thisLoad == loadCount { state = lists.isEmpty ? .idle : .loaded }
        } catch {
            guard thisLoad == loadCount else { return }
            state = .failed((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }

    /// Loads prices for the shown list; asks again a few times while the backend reports symbols as refreshing.
    public func refreshPrices() {
        priceTask?.cancel()
        guard let list = selected, !list.items.isEmpty else {
            isUpdatingPrices = false
            return
        }
        let market = market
        let symbols = list.items.map(\.symbol)
        isUpdatingPrices = true
        priceError = nil
        priceTask = Task { [weak self] in
            guard let self else { return }
            await self.pollPrices(market: market, symbols: symbols)
        }
    }

    /// Waits for the current price update to end (used by tests and pull to refresh).
    public func waitForPrices() async { await priceTask?.value }

    private func pollPrices(market: WatchlistMarket, symbols: [String]) async {
        var attempt = 0
        while !Task.isCancelled {
            do {
                let batch = try await marketData.quotes(market: market, symbols: symbols)
                guard !Task.isCancelled, market == self.market else { return }
                for quote in batch.quotes { quotes[quote.symbol.uppercased()] = quote }
                if batch.refreshing.isEmpty || attempt >= maxRepolls { break }
                attempt += 1
                try await Task.sleep(for: repollDelay)
            } catch is CancellationError {
                return
            } catch {
                priceError = "Prices could not be loaded. " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
                break
            }
        }
        if !Task.isCancelled { isUpdatingPrices = false }
    }
}

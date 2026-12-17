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

    /// The outcome of a change that failed, or of an import.
    public private(set) var actionMessage: String?
    public private(set) var isImporting = false
    private var favoritesInFlight: Set<String> = []

    private var loadCount = 0
    private var priceTask: Task<Void, Never>?
    public let service: any WatchlistsServicing
    private let marketData: any MarketDataServicing
    private let repollDelay: Duration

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
        actionMessage = nil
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

    public func remove(_ item: WatchlistItem, from list: Watchlist) async {
        actionMessage = nil
        do {
            try await service.remove(symbol: item.symbol, from: list)
        } catch APIError.server(404, _, _) {
            actionMessage = "\(item.symbol) was no longer in \(list.name)."
        } catch {
            actionMessage = "\(item.symbol) was not removed. " + Self.message(error)
            return
        }
        lists = lists.map { $0.id == list.id ? $0.with(items: $0.items.filter { $0.symbol != item.symbol }) : $0 }
    }

    /// The star shows at once and is put back if saving fails.
    public func toggleFavorite(_ item: WatchlistItem) async {
        guard favoritesInFlight.insert(item.symbol).inserted else { return }
        defer { favoritesInFlight.remove(item.symbol) }
        actionMessage = nil
        let asked = market
        let wanted = !item.isFavorite
        mark(item.symbol, wanted)
        do {
            try await service.setStockFavorite(market: asked, symbol: item.symbol, isFavorite: wanted)
        } catch {
            if asked == market { mark(item.symbol, !wanted) }
            actionMessage = "The favorite was not saved. " + Self.message(error)
        }
    }

    public func toggleFavorite(list: Watchlist) async {
        let key = "list \(list.id)"
        guard favoritesInFlight.insert(key).inserted else { return }
        defer { favoritesInFlight.remove(key) }
        actionMessage = nil
        let wanted = !list.isFavorite
        lists = lists.map { $0.id == list.id ? $0.with(isFavorite: wanted) : $0 }
        do {
            try await service.setListFavorite(id: list.id, isFavorite: wanted)
        } catch {
            lists = lists.map { $0.id == list.id ? $0.with(isFavorite: !wanted) : $0 }
            actionMessage = "The favorite was not saved. " + Self.message(error)
        }
    }

    /// Nil, with a message, when the file cannot be had.
    public func exportCSV() async -> Data? {
        actionMessage = nil
        do {
            return try await service.exportCSV(market: market)
        } catch {
            actionMessage = "Exporting the CSV failed. " + Self.message(error)
            return nil
        }
    }

    public func importCSV(fileName: String, contents: Data) async {
        guard !isImporting else { return }
        guard contents.count <= 5 * 1024 * 1024 else {
            actionMessage = "CSV files must be 5 MB or smaller."
            return
        }
        isImporting = true
        defer { isImporting = false }
        do {
            let summary = try await service.importCSV(market: market, fileName: fileName, contents: contents)
            actionMessage = summary.message
            await load()
        } catch {
            actionMessage = "The import failed. " + Self.message(error)
        }
    }

    public func report(_ message: String) { actionMessage = message }

    private func mark(_ symbol: String, _ isFavorite: Bool) {
        lists = lists.map { list in
            list.with(items: list.items.map { item in
                item.symbol == symbol ? WatchlistItem(id: item.id, symbol: symbol, name: item.name, isFavorite: isFavorite) : item
            })
        }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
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
        do {
            try await QuotePolling.poll(service: marketData, market: market, symbols: symbols, repollDelay: repollDelay) { batch in
                guard market == self.market else { return }
                for quote in batch.quotes { self.quotes[quote.symbol.uppercased()] = quote }
            }
        } catch is CancellationError {
            return
        } catch {
            priceError = "Prices could not be loaded. " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
        if !Task.isCancelled { isUpdatingPrices = false }
    }
}

import Foundation
import Observation

/// One chosen column under a row's price: its label and text, or the 52-week range, which the row draws as a bar.
public struct WatchlistExtra: Equatable, Sendable {
    public let label: String
    public let value: String
    public let range: WeekRange?
}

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
    private var favoritesInFlight: Set<String> = []

    private var loadCount = 0
    private var priceTask: Task<Void, Never>?
    public let service: any WatchlistsServicing
    private let marketData: any MarketDataServicing
    private let repollDelay: Duration
    private let columnPreferences: (any ColumnPreferencesServicing)?
    /// The first columns the person chose that the row does not show already, in order; each row shows these under its price.
    public private(set) var extraColumns: [WatchlistColumn] = []
    /// Every column the person chose, in order, for the table view.
    public private(set) var chosenKeys: [String] = WatchlistColumn.defaultKeys
    /// The column the table is sorted by (its key) and the direction; nil is favorites first, then by symbol.
    public private(set) var sortKey: String?
    public private(set) var sortAscending = true

    public init(service: any WatchlistsServicing, marketData: any MarketDataServicing = DemoMarketDataService(),
                market: WatchlistMarket = .us, repollDelay: Duration = .seconds(3),
                columns: (any ColumnPreferencesServicing)? = nil) {
        self.service = service
        self.columnPreferences = columns
        self.marketData = marketData
        self.market = market
        self.repollDelay = repollDelay
    }

    public func quote(for item: WatchlistItem) -> Quote? { quotes[item.symbol.uppercased()] }

    /// The 52-week range of a stock; nil while the price, the low or the high is missing.
    public func weekRange(for item: WatchlistItem) -> WeekRange? { WeekRange(quote: quote(for: item)) }

    /// The extra values of a row, in the order of the person's columns; empty without chosen columns.
    public func extras(for item: WatchlistItem) -> [WatchlistExtra] {
        guard let quote = quote(for: item) else { return [] }
        return extraColumns.map { column in
            WatchlistExtra(label: column.label, value: column.text(quote.extras[column.key], market: market),
                           range: column.key == WeekRange.columnKey ? WeekRange(quote: quote) : nil)
        }
    }

    /// Reads the person's chosen columns (the same choice as on the web) and, when they changed, asks for the prices again.
    public func loadColumns(refresh: Bool = true) async {
        guard let columnPreferences, let keys = try? await columnPreferences.columns() else { return }
        let wanted = keys.filter { !WatchlistColumn.rowKeys.contains($0) }.prefix(WatchlistColumn.rowExtras)
            .compactMap { key in WatchlistColumn.all.first { $0.key == key } }
        guard wanted != extraColumns || keys != chosenKeys else { return }
        // Prices are asked for again only when the columns need, or needed, more than the price.
        let affectsPrices = hasChosenDetails(keys) || hasChosenDetails(chosenKeys)
        chosenKeys = keys
        if sortKey != nil, !tableColumns.contains(where: { $0.key == sortKey }) { sortKey = nil }
        extraColumns = wanted
        if refresh, affectsPrices, state == .loaded { refreshPrices() }
    }

    private func hasChosenDetails(_ keys: [String]) -> Bool { keys.contains { !WatchlistColumn.rowKeys.contains($0) } }

    /// The columns of the table view: all the chosen ones that have a cell.
    public var tableColumns: [WatchlistColumn] { WatchlistTable.columns(for: chosenKeys) }

    /// The items of a list as the table shows them, sorted by the tapped column.
    public func tableItems(of list: Watchlist) -> [WatchlistItem] {
        WatchlistTable.sorted(list.items, by: tableColumns.first { $0.key == sortKey }, ascending: sortAscending) { quote(for: $0) }
    }

    public func cell(_ item: WatchlistItem, _ column: WatchlistColumn, currency: String) -> String {
        WatchlistTable.cell(item, column, quote: quote(for: item), currency: currency, market: market)
    }

    /// A tap on a column header: sorts by it, a second tap turns the direction round, a third goes back to the usual order.
    public func toggleSort(_ column: WatchlistColumn) {
        if sortKey != column.key {
            sortKey = column.key
            sortAscending = true
        } else if sortAscending {
            sortAscending = false
        } else {
            sortKey = nil
            sortAscending = true
        }
    }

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
            let loaded = try await service.watchlists(market: market)
            guard thisLoad == loadCount else { return }
            lists = loaded
            if !loaded.contains(where: { $0.id == selectedID }) { selectedID = loaded.first?.id }
            state = .loaded
            await loadColumns(refresh: false)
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

    /// Moves lists by dragging. The new order shows at once and is put back, with a message, if saving fails.
    public func moveLists(from source: IndexSet, to destination: Int) async {
        let before = lists
        let asked = market
        let moved = ListOrder.moved(lists, from: source, to: destination)
        guard moved.map(\.id) != before.map(\.id) else { return }
        actionMessage = nil
        lists = moved
        do {
            try await service.saveListOrder(market: asked, ids: moved.map(\.id))
        } catch {
            if asked == market { lists = before }
            actionMessage = "The order was not saved. " + Self.message(error)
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
        let details = hasChosenDetails(chosenKeys)
        isUpdatingPrices = true
        priceError = nil
        priceTask = Task { [weak self] in
            guard let self else { return }
            await self.pollPrices(market: market, symbols: symbols, details: details)
        }
    }

    /// Waits for the current price update to end (used by tests and pull to refresh).
    public func waitForPrices() async { await priceTask?.value }

    private func pollPrices(market: WatchlistMarket, symbols: [String], details: Bool) async {
        do {
            try await QuotePolling.poll(service: marketData, market: market, symbols: symbols, repollDelay: repollDelay, details: details) { batch in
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

import Foundation
import Observation

/// The "+" beside a stock or ETF ticker: asks which watchlist of its market to save it to, marks the lists that hold it
/// already, and warns when the ticker is not in the market's symbol list (the AI can write a wrong one).
@MainActor @Observable
public final class SaveToWatchlistModel {
    public enum State: Equatable, Sendable {
        case loading, loaded
        case failed(String)
    }

    public let stock: StockRef
    public private(set) var state: State = .loading
    public private(set) var lists: [Watchlist] = []
    /// Set when the ticker is not in the symbol list; nil when it is, or when the list cannot be checked.
    public private(set) var warning: String?
    /// The outcome of the last save, in words.
    public private(set) var note: String?
    public private(set) var isSaving = false
    /// Lists saved to since the popup opened.
    public private(set) var addedTo: [String] = []

    /// The star was tapped: the stock is also marked as a favorite once a list holds it.
    public let starsStock: Bool
    private let watchlists: any WatchlistsServicing
    private let symbols: (any SymbolSearchServicing)?

    public init(stock: StockRef, watchlists: any WatchlistsServicing, symbols: (any SymbolSearchServicing)? = nil,
                starsStock: Bool = false) {
        self.starsStock = starsStock
        self.stock = stock
        self.watchlists = watchlists
        self.symbols = symbols
    }

    /// The find box: keeps the lists whose name holds the text (any case).
    public var query = ""
    /// The lists ticked for saving (ids); a list that holds the stock already cannot be ticked.
    public private(set) var selected: Set<Int> = []

    public func holds(_ list: Watchlist) -> Bool { list.holds(stock.symbol) }

    /// The lists the find box lets through.
    public var shown: [Watchlist] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        return text.isEmpty ? lists : lists.filter { $0.name.lowercased().contains(text) }
    }

    public func isSelected(_ list: Watchlist) -> Bool { selected.contains(list.id) }

    public func toggle(_ list: Watchlist) {
        guard !holds(list) else { return }
        if selected.contains(list.id) { selected.remove(list.id) } else { selected.insert(list.id) }
        note = nil
    }

    /// Saves the stock to every ticked list, one after the other; a list that fails stays ticked and is named in the note.
    public func saveSelected() async {
        let chosen = lists.filter { selected.contains($0.id) && !holds($0) }
        guard !chosen.isEmpty, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        note = nil
        var failed: [String] = []
        var reason = ""
        var saved: [String] = []
        for list in chosen {
            do {
                let items = try await watchlists.add(symbol: stock.symbol, name: stock.name, to: list)
                lists = lists.map { $0.id == list.id ? $0.with(items: $0.items + items) : $0 }
                selected.remove(list.id)
                addedTo.append(list.name)
                saved.append(list.name)
            } catch is CancellationError {
                return
            } catch {
                failed.append(list.name)
                reason = Self.message(error)
            }
        }
        if failed.isEmpty {
            note = "\(stock.symbol) added to \(saved.joined(separator: ", "))."
        } else {
            note = (saved.isEmpty ? "" : "\(stock.symbol) added to \(saved.joined(separator: ", ")). ")
                + "\(stock.symbol) was not added to \(failed.joined(separator: ", ")). " + reason
        }
        if starsStock, !saved.isEmpty { await star() }
    }

    private func star() async {
        let symbol = WatchlistSymbol.normalized(stock.symbol, market: stock.market)
        do {
            try await watchlists.setStockFavorite(market: stock.market, symbol: symbol, isFavorite: true)
            note = (note ?? "") + " It is a favorite now."
        } catch {
            note = (note ?? "") + " The favorite was not saved. " + Self.message(error)
        }
    }

    public func load() async {
        async let check: Void = checkTicker()
        do {
            lists = try await watchlists.watchlists(market: stock.market)
            state = .loaded
        } catch is CancellationError {
            return
        } catch {
            state = .failed(Self.message(error))
        }
        await check
    }

    /// Saves the stock to a list that does not hold it yet; the list then shows as holding it.
    public func add(to list: Watchlist) async {
        guard !isSaving, !holds(list) else { return }
        isSaving = true
        defer { isSaving = false }
        note = nil
        do {
            let saved = try await watchlists.add(symbol: stock.symbol, name: stock.name, to: list)
            lists = lists.map { $0.id == list.id ? $0.with(items: $0.items + saved) : $0 }
            addedTo.append(list.name)
            note = "\(stock.symbol) added to \(list.name)."
        } catch {
            note = "\(stock.symbol) was not added to \(list.name). " + Self.message(error)
        }
    }

    private func checkTicker() async {
        guard let symbols else { return }
        let wanted = WatchlistSymbol.normalized(stock.symbol, market: stock.market)
        guard let found = try? await symbols.search(market: stock.market, query: wanted) else { return }
        let known = found.contains { WatchlistSymbol.normalized($0.symbol, market: stock.market) == wanted }
        warning = known ? nil : "\(stock.symbol) is not in the \(stock.market == .us ? "US" : "NSE") symbol list. "
            + "The AI can write a wrong ticker, so check it before you save."
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

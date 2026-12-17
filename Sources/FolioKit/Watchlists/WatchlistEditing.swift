import Foundation
import Observation

public enum WatchlistSymbol {
    /// The ticker as compared across the app: upper case, and without .NS or .BO in India.
    public static func normalized(_ symbol: String, market: WatchlistMarket) -> String {
        var ticker = symbol.trimmingCharacters(in: .whitespaces).uppercased()
        if market == .india, ticker.hasSuffix(".NS") || ticker.hasSuffix(".BO") { ticker.removeLast(3) }
        return ticker
    }
}

extension Watchlist {
    public func holds(_ symbol: String) -> Bool {
        let wanted = WatchlistSymbol.normalized(symbol, market: market)
        return items.contains { WatchlistSymbol.normalized($0.symbol, market: market) == wanted }
    }

    func with(items: [WatchlistItem]? = nil, isFavorite: Bool? = nil) -> Watchlist {
        Watchlist(id: id, name: name, market: market, currency: currency,
                  isFavorite: isFavorite ?? self.isFavorite, items: items ?? self.items)
    }
}

/// The answer of a CSV import. Imports only add.
public struct WatchlistImportSummary: Decodable, Equatable, Sendable {
    public let watchlistsCreated: Int
    public let watchlistsUpdated: Int?
    public let itemsCreated: Int
    public let itemsSkipped: Int?
    public let itemsInvalid: Int?
    public let watchlistNames: [String]

    public var message: String {
        func count(_ value: Int, _ word: String) -> String { "\(value) \(word)\(value == 1 ? "" : "s")" }
        var lists = [count(watchlistsCreated, "new watchlist")]
        if let watchlistsUpdated, watchlistsUpdated > 0 { lists.append("\(count(watchlistsUpdated, "existing watchlist")) updated") }
        var symbols = ["\(count(itemsCreated, "symbol")) added"]
        if let itemsSkipped, itemsSkipped > 0 { symbols.append("\(itemsSkipped) already present") }
        if let itemsInvalid, itemsInvalid > 0 { symbols.append("\(itemsInvalid) invalid skipped") }
        return "Imported: \(lists.joined(separator: ", ")); \(symbols.joined(separator: ", "))."
    }
}

/// Picks stocks and ETFs from the symbol search and saves them to one watchlist.
@MainActor @Observable
public final class AddStockViewModel: Identifiable {
    public var query = ""
    public private(set) var matches: [SymbolMatch] = []
    public private(set) var note: String?
    public private(set) var list: Watchlist
    public private(set) var isSaving = false
    /// True once something was saved, so that the screen behind reloads.
    public private(set) var hasAdded = false

    private let symbols: any SymbolSearchServicing
    private let service: any WatchlistsServicing

    public init(list: Watchlist, symbols: any SymbolSearchServicing, service: any WatchlistsServicing) {
        self.list = list
        self.symbols = symbols
        self.service = service
    }

    /// Call after `query` changes; an answer for an older query is dropped.
    public func search() async {
        let asked = query.trimmingCharacters(in: .whitespaces)
        guard !asked.isEmpty else {
            matches = []
            note = nil
            return
        }
        do {
            let found = try await symbols.search(market: list.market, query: asked)
            guard asked == query.trimmingCharacters(in: .whitespaces), !Task.isCancelled else { return }
            matches = found
            note = found.isEmpty ? "No symbols match “\(asked)”." : nil
        } catch is CancellationError {
            return
        } catch {
            matches = []
            note = "Symbol search is not available right now."
        }
    }

    public func add(_ match: SymbolMatch) async {
        guard !isSaving, !list.holds(match.symbol) else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved = try await service.add(symbol: match.symbol, name: match.name, to: list)
            list = list.with(items: list.items + saved)
            hasAdded = true
            note = "\(match.symbol) added to \(list.name)."
        } catch {
            note = "\(match.symbol) was not added. " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }
}

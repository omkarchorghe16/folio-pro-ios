import Foundation
import Observation

/// The ETFs of a market by type, with favorite types and ETFs, and prices for the type that is open.
@MainActor @Observable
public final class EtfViewModel {
    public enum State: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var market: WatchlistMarket = .us
    public private(set) var catalog = EtfCatalog()
    public private(set) var quotes: [String: Quote] = [:]
    public private(set) var isUpdatingPrices = false
    public private(set) var message: String?
    public var query = ""

    private var saving: Set<String> = []
    private let service: any EtfCatalogServicing
    private let marketData: any MarketDataServicing
    private let repollDelay: Duration

    public init(service: any EtfCatalogServicing, marketData: any MarketDataServicing,
                repollDelay: Duration = .seconds(3)) {
        self.service = service
        self.marketData = marketData
        self.repollDelay = repollDelay
    }

    private var types: [EtfGroup] { catalog.categories.filter { $0.kind == "TYPE" } }

    /// Types whose name, or one of whose tickers, contains the filter text; in the user's order.
    public var shownTypes: [EtfGroup] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return types }
        return types.filter { type in
            type.name.lowercased().contains(text) || etfs(in: type).contains {
                $0.symbol.lowercased().contains(text) || ($0.name?.lowercased().contains(text) ?? false)
            }
        }
    }

    public var favoriteTypes: [EtfGroup] { shownTypes.filter(\.favorite) }
    public var otherTypes: [EtfGroup] { shownTypes.filter { !$0.favorite } }

    /// The starred ETFs by ticker; the filter also looks at their names.
    public var favoriteEtfs: [Etf] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        return catalog.etfs
            .filter { $0.favorite && (text.isEmpty || $0.symbol.lowercased().contains(text) || ($0.name?.lowercased().contains(text) ?? false)) }
            .sorted { $0.symbol < $1.symbol }
    }

    public func type(_ id: Int) -> EtfGroup? { types.first { $0.id == id } }

    public func etfs(in type: EtfGroup) -> [Etf] {
        let byID = Dictionary(catalog.etfs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return type.etfIds.compactMap { byID[$0] }
    }

    /// Names of the types an ETF is in, which its analysis is told.
    public func typeNames(of etf: Etf) -> [String] { types.filter { $0.etfIds.contains(etf.id) }.map(\.name) }

    public func select(market newMarket: WatchlistMarket) async {
        guard newMarket != market else { return }
        market = newMarket
        catalog = EtfCatalog()
        quotes = [:]
        query = ""
        message = nil
        await load()
    }

    public func load() async {
        let asked = market
        if catalog.categories.isEmpty { state = .loading }
        do {
            let loaded = try await service.catalog(market: asked)
            guard asked == market else { return }
            catalog = loaded
            state = .loaded
        } catch is CancellationError {
            if asked == market { state = catalog.categories.isEmpty ? .idle : .loaded }
        } catch {
            guard asked == market else { return }
            state = .failed(Self.message(error))
        }
    }

    public func loadPrices(of type: EtfGroup) async {
        let asked = market
        let symbols = etfs(in: type).map(\.symbol)
        guard !symbols.isEmpty else { return }
        isUpdatingPrices = true
        defer { isUpdatingPrices = false }
        do {
            try await QuotePolling.poll(service: marketData, market: asked, symbols: symbols, repollDelay: repollDelay) { batch in
                guard asked == self.market else { return }
                for quote in batch.quotes { self.quotes[quote.symbol] = quote }
            }
        } catch is CancellationError {
            return
        } catch {
            message = "Prices could not be loaded. " + Self.message(error)
        }
    }

    /// Types can be moved while the list is not filtered.
    public var canReorderTypes: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Moves types within the favorites or within the others. The new order shows at once and is put back, with a
    /// message, if saving fails.
    public func moveTypes(favorites inFavorites: Bool, from source: IndexSet, to destination: Int) async {
        guard canReorderTypes else { return }
        let section = (inFavorites ? favoriteTypes : otherTypes).map(\.id)
        let moved = ListOrder.moved(section, from: source, to: destination)
        guard moved != section else { return }
        let first = inFavorites ? moved : favoriteTypes.map(\.id)
        let second = inFavorites ? otherTypes.map(\.id) : moved
        let ids = first + second
        let before = catalog
        let asked = market
        message = nil
        // The types take the places the types had; groups of the other kind stay where they are.
        let byID = Dictionary(catalog.categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var newTypes = ids.compactMap { byID[$0] }.makeIterator()
        catalog.categories = catalog.categories.map { $0.kind == "TYPE" ? (newTypes.next() ?? $0) : $0 }
        do {
            try await service.saveTypeOrder(market: asked, ids: ids)
        } catch {
            if asked == market { catalog = before }
            message = "The order was not saved. " + Self.message(error)
        }
    }

    /// Moves ETFs within a type.
    public func moveEtfs(in type: EtfGroup, from source: IndexSet, to destination: Int) async {
        let ids = ListOrder.moved(type.etfIds, from: source, to: destination)
        guard ids != type.etfIds else { return }
        let before = catalog
        let asked = market
        message = nil
        setEtfIDs(ids, of: type.id)
        do {
            try await service.saveEtfOrder(market: asked, typeID: type.id, ids: ids)
        } catch {
            if asked == market { catalog = before }
            message = "The order was not saved. " + Self.message(error)
        }
    }

    private func setEtfIDs(_ ids: [Int], of typeID: Int) {
        for index in catalog.categories.indices where catalog.categories[index].id == typeID {
            catalog.categories[index].etfIds = ids
        }
    }

    public func toggleFavorite(type: EtfGroup) async {
        let wanted = !type.favorite
        await save(key: "type \(type.id)", apply: { self.mark(typeID: type.id, $0) }, wanted: wanted) {
            try await self.service.setTypeFavorite(market: $0, typeID: type.id, isFavorite: wanted)
        }
    }

    public func toggleFavorite(etf: Etf) async {
        let wanted = !etf.favorite
        await save(key: "etf \(etf.id)", apply: { self.mark(etfID: etf.id, $0) }, wanted: wanted) {
            try await self.service.setFavorite(market: $0, etfID: etf.id, isFavorite: wanted)
        }
    }

    /// The star shows at once and is put back if saving fails.
    private func save(key: String, apply: (Bool) -> Void, wanted: Bool,
                      request: (WatchlistMarket) async throws -> Void) async {
        guard saving.insert(key).inserted else { return }
        defer { saving.remove(key) }
        message = nil
        let asked = market
        apply(wanted)
        do {
            try await request(asked)
        } catch {
            if asked == market { apply(!wanted) }
            message = "The favorite was not saved. " + Self.message(error)
        }
    }

    private func mark(typeID: Int, _ favorite: Bool) {
        for index in catalog.categories.indices where catalog.categories[index].id == typeID {
            catalog.categories[index].favorite = favorite
        }
    }

    private func mark(etfID: Int, _ favorite: Bool) {
        for index in catalog.etfs.indices where catalog.etfs[index].id == etfID {
            catalog.etfs[index].favorite = favorite
        }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

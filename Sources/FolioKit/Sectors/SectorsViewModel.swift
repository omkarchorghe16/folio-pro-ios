import Foundation
import Observation

/// The state of the Sectors screen: the list of one market with the user's favorites first.
@MainActor @Observable
public final class SectorsViewModel {
    public enum State: Equatable, Sendable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var market: ResearchMarket
    public private(set) var sectors: [ResearchSector] = []
    public private(set) var favoriteIDs: Set<Int> = []
    /// A failed star change; the star has been put back.
    public private(set) var actionError: String?

    /// The find box: keeps the sectors whose name or description contains the text.
    public var query = ""

    private var order: [Int] = []
    private var loadCount = 0
    private let service: any SectorsServicing

    public init(service: any SectorsServicing, market: ResearchMarket = .us) {
        self.service = service
        self.market = market
    }

    /// Favorites first, then the others, each in the user's saved order.
    public var arranged: [ResearchSector] {
        SectorOrdering.arrange(sectors, favorites: favoriteIDs, order: order)
    }

    public var shown: [ResearchSector] { arranged.filter { $0.matches(query) } }

    /// Sectors can be moved while the list is not filtered.
    public var canReorder: Bool { !sectors.isEmpty && query.trimmingCharacters(in: .whitespaces).isEmpty }

    public var isEmpty: Bool { state == .loaded && sectors.isEmpty }

    public func select(market newMarket: ResearchMarket) async {
        guard newMarket != market else { return }
        market = newMarket
        query = ""
        sectors = []
        favoriteIDs = []
        order = []
        await load()
    }

    /// Loads the list, favorites and order together. A result that arrives after a newer load started is dropped.
    public func load() async {
        loadCount += 1
        let thisLoad = loadCount
        let loadedMarket = market
        if sectors.isEmpty { state = .loading }
        do {
            async let list = service.listSectors(market: loadedMarket)
            async let favorites = service.favoriteSectorIDs(market: loadedMarket)
            async let savedOrder = service.sectorOrder(market: loadedMarket)
            let (newSectors, newFavorites, newOrder) = try await (list, favorites, savedOrder)
            guard thisLoad == loadCount else { return }
            sectors = newSectors
            favoriteIDs = newFavorites
            order = newOrder
            state = .loaded
        } catch is CancellationError {
            if thisLoad == loadCount { state = sectors.isEmpty ? .idle : .loaded }
        } catch {
            guard thisLoad == loadCount else { return }
            state = .failed(Self.message(for: error))
        }
    }

    /// Stars or unstars a sector at once and puts the star back if the save fails.
    public func toggleFavorite(_ sector: ResearchSector) async {
        let wasFavorite = favoriteIDs.contains(sector.id)
        actionError = nil
        setLocal(sector.id, isFavorite: !wasFavorite)
        do {
            try await service.setFavorite(market: market, sectorID: sector.id, isFavorite: !wasFavorite)
        } catch is CancellationError {
            setLocal(sector.id, isFavorite: wasFavorite)
        } catch {
            setLocal(sector.id, isFavorite: wasFavorite)
            actionError = "The star could not be saved. " + Self.message(for: error)
        }
    }

    /// Moves rows of the shown list by dragging. The new order shows at once and is put back if saving fails.
    public func move(from source: IndexSet, to destination: Int) async {
        guard canReorder else { return }
        let before = order
        let askedMarket = market
        let ids = ListOrder.moved(arranged.map(\.id), from: source, to: destination)
        guard ids != arranged.map(\.id) else { return }
        actionError = nil
        order = ids
        do {
            try await service.saveSectorOrder(market: askedMarket, ids: ids)
        } catch {
            if askedMarket == market { order = before }
            actionError = "The order could not be saved. " + Self.message(for: error)
        }
    }

    public func clearActionError() { actionError = nil }

    private func setLocal(_ id: Int, isFavorite: Bool) {
        if isFavorite { favoriteIDs.insert(id) } else { favoriteIDs.remove(id) }
    }

    private static func message(for error: Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

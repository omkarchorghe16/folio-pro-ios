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

    private var loadCount = 0
    private let service: any WatchlistsServicing

    public init(service: any WatchlistsServicing, market: WatchlistMarket = .us) {
        self.service = service
        self.market = market
    }

    public var selected: Watchlist? { lists.first { $0.id == selectedID } ?? lists.first }
    public var isEmpty: Bool { state == .loaded && lists.isEmpty }

    public func select(list: Watchlist) { selectedID = list.id }

    public func select(market newMarket: WatchlistMarket) async {
        guard newMarket != market else { return }
        market = newMarket
        lists = []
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
        } catch is CancellationError {
            if thisLoad == loadCount { state = lists.isEmpty ? .idle : .loaded }
        } catch {
            guard thisLoad == loadCount else { return }
            state = .failed((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }
}

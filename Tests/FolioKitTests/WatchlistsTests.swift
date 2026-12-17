import Foundation
import Testing
@testable import FolioKit

struct WatchlistsTests {
    @Test func decodesARealTrimmedAnswerFromThePath() async throws {
        let transport = StubTransport([.init(body: try Fixture.data("watchlists-india"))])
        let service = WatchlistsService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
        let lists = try await service.watchlists(market: .india)

        #expect(!lists.isEmpty)
        #expect(lists[0].market == .india)
        #expect(lists[0].currency == "INR")
        #expect(transport.requests.first?.url?.absoluteString == "http://mac.local:8090/api/v1/watchlists?market=INDIA")
    }

    @Test func theMarketIsDecodedInAnyCase() throws {
        for (text, market) in [("US", WatchlistMarket.us), ("India", .india), ("INDIA", .india)] {
            let json = Data(#"{"id":1,"name":"n","market":"\#(text)","currency":"X","isFavorite":false,"items":[]}"#.utf8)
            #expect(try JSONDecoder().decode(Watchlist.self, from: json).market == market)
        }
    }

    @Test func listsAndItemsAreArrangedFavoritesFirst() {
        let a = WatchlistItem(id: 1, symbol: "B", name: "b")
        let b = WatchlistItem(id: 2, symbol: "C", name: "c", isFavorite: true)
        let c = WatchlistItem(id: 3, symbol: "A", name: "a")
        let list = Watchlist(id: 1, name: "x", market: .us, currency: "USD", items: [a, b, c])
        #expect(list.sortedItems.map(\.symbol) == ["C", "A", "B"])

        let lists = [
            Watchlist(id: 1, name: "beta", market: .us, currency: "USD"),
            Watchlist(id: 2, name: "Zed", market: .us, currency: "USD", isFavorite: true),
            Watchlist(id: 3, name: "alpha", market: .us, currency: "USD"),
        ]
        #expect(Watchlist.arranged(lists).map(\.id) == [2, 3, 1])
    }
}

private final class FakeWatchlistsService: WatchlistsServicing, @unchecked Sendable {
    var result: Result<[Watchlist], APIError> = .success([])
    func watchlists(market: WatchlistMarket) async throws -> [Watchlist] { try result.get() }
    func add(symbol: String, name: String, to list: Watchlist) async throws -> [WatchlistItem] { [] }
    func remove(symbol: String, from list: Watchlist) async throws {}
    func setStockFavorite(market: WatchlistMarket, symbol: String, isFavorite: Bool) async throws {}
    func setListFavorite(id: Int, isFavorite: Bool) async throws {}
    func exportCSV(market: WatchlistMarket) async throws -> Data { Data() }
    func importCSV(market: WatchlistMarket, fileName: String, contents: Data) async throws -> WatchlistImportSummary {
        throw APIError.network("unused")
    }
}

@MainActor
struct WatchlistsViewModelTests {
    @Test func loadsSelectsTheFirstAndKeepsAChoice() async {
        let service = FakeWatchlistsService()
        service.result = .success(try! await DemoWatchlistsService().watchlists(market: .us))
        let model = WatchlistsViewModel(service: service)
        await model.load()

        #expect(model.state == .loaded)
        #expect(model.selected?.name == "Favorites")
        model.select(list: model.lists[1])
        await model.load()
        #expect(model.selected?.name == "Core")
    }

    @Test func emptyAndFailedStates() async {
        let service = FakeWatchlistsService()
        let model = WatchlistsViewModel(service: service)
        await model.load()
        #expect(model.isEmpty)

        service.result = .failure(.network("offline"))
        await model.load()
        guard case .failed = model.state else { Issue.record("expected failure"); return }
    }

    @Test func switchingMarketReloads() async {
        let model = WatchlistsViewModel(service: DemoWatchlistsService())
        await model.load()
        await model.select(market: .india)
        #expect(model.market == .india)
        #expect(model.lists.allSatisfy { $0.market == .india })
    }
}

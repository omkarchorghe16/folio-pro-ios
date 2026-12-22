import Foundation
import Testing
@testable import FolioKit

private let listsJSON = """
[{"id":4,"name":"Ideas","market":"India","currency":"INR","userId":1,"isFavorite":false,
  "items":[{"id":1,"symbol":"AAA","name":"Alpha","isFavorite":false},{"id":2,"symbol":"BBB.NS","name":"Beta","isFavorite":false}]}]
"""

private func service(_ transport: StubTransport) -> WatchlistsService {
    WatchlistsService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
}

private func reply(_ json: String, status: Int = 200) -> StubTransport.Reply {
    .init(status: status, body: Data(json.utf8))
}

struct WatchlistWriteTests {
    private let list = Watchlist(id: 4, name: "Ideas", market: .india, currency: "INR",
                                 items: [WatchlistItem(id: 2, symbol: "BBB.NS", name: "Beta")])

    @Test func writesGoToTheMarketsPathsForTheUser() async throws {
        let transport = StubTransport(json: "[]")
        let watchlists = service(transport)
        _ = try await watchlists.add(symbol: "AAA", name: String(repeating: "n", count: 200), to: list)
        try await watchlists.remove(symbol: "M&M", from: list)
        try await watchlists.setStockFavorite(market: .us, symbol: "AAA", isFavorite: true)
        try await watchlists.setListFavorite(id: 4, isFavorite: false)

        let sent = transport.requests.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")?\($0.url?.query ?? "")" }
        #expect(sent == ["POST /api/v1/watchlists/india/4/items?userId=1",
                         "DELETE /api/v1/watchlists/india/4/items/M&M?userId=1",
                         "PUT /api/v1/watchlists/us/favorite-symbols/AAA?userId=1",
                         "PATCH /api/v1/watchlists/4/favorite?userId=1"])
        #expect((transport.requests[0].httpBody?.count ?? 0) < 220)
        #expect(list.holds("bbb") && !list.holds("AAA"))
    }
}

@MainActor
struct WatchlistActionTests {
    private func model(_ replies: [StubTransport.Reply]) async -> WatchlistsViewModel {
        let model = WatchlistsViewModel(service: service(StubTransport([reply(listsJSON)] + replies)), market: .india)
        await model.load()
        return model
    }

    @Test func removingDropsTheRowOnlyWhenItWorked() async {
        let failed = await model([reply("{}", status: 500)])
        await failed.remove(failed.lists[0].items[0], from: failed.lists[0])
        #expect(failed.lists[0].items.count == 2 && failed.actionMessage?.hasPrefix("AAA was not removed.") == true)

        let gone = await model([reply("{}", status: 404)])
        await gone.remove(gone.lists[0].items[0], from: gone.lists[0])
        #expect(gone.lists[0].items.map(\.symbol) == ["BBB.NS"])
    }

    @Test func aFavoriteThatCannotBeSavedIsPutBack() async {
        let saved = await model([reply("", status: 204)])
        await saved.toggleFavorite(saved.lists[0].items[0])
        #expect(saved.lists[0].items[0].isFavorite)

        let failed = await model([reply("{}", status: 500)])
        await failed.toggleFavorite(failed.lists[0].items[0])
        await failed.toggleFavorite(list: failed.lists[0])
        #expect(!failed.lists[0].items[0].isFavorite && !failed.lists[0].isFavorite)
    }

    @Test func draggingListsSavesTheOrderForTheUserAndAFailurePutsItBack() async throws {
        let two = #"[{"id":1,"name":"A","market":"INDIA","currency":"INR","isFavorite":false,"items":[]},{"id":2,"name":"B","market":"INDIA","currency":"INR","isFavorite":false,"items":[]}]"#
        let transport = StubTransport([reply(two), reply("", status: 204), reply("{}", status: 500)])
        let model = WatchlistsViewModel(service: service(transport), market: .india)
        await model.load()
        await model.moveLists(from: [1], to: 0)
        #expect(model.lists.map(\.id) == [2, 1])
        let put = try #require(transport.requests.last)
        #expect(put.httpMethod == "PUT" && put.url?.path == "/api/v1/watchlists/india/order" && put.url?.query == "userId=1")
        #expect(String(decoding: put.httpBody ?? Data(), as: UTF8.self) == #"{"watchlistIds":[2,1]}"#)
        await model.moveLists(from: [0], to: 2)
        #expect(model.lists.map(\.id) == [2, 1] && model.actionMessage?.hasPrefix("The order was not saved.") == true)
    }

    @Test func addingFromTheSearchOnce() async {
        let list = Watchlist(id: 1, name: "Core", market: .us, currency: "USD")
        let add = AddStockViewModel(list: list, symbols: DemoSymbolSearchService(), service: DemoWatchlistsService())
        add.query = "cc"
        await add.search()
        await add.add(add.matches[0])
        await add.add(add.matches[0])
        #expect(add.list.items.map(\.symbol) == ["CCC"] && add.hasAdded)
        #expect(add.note == "CCC added to Core.")
    }

    @Test func theStockPageAddsToAList() async {
        let transport = StubTransport([reply(#"{"detail":"Duplicate"}"#, status: 400)])
        let page = StockPageViewModel(stock: StockRef(market: .us, symbol: "AAA", name: "A"),
                                      stockData: DemoStockDataService(), watchlists: service(transport))
        await page.add(to: Watchlist(id: 1, name: "Core", market: .us, currency: "USD"))
        #expect(page.addError == "Not added to Core. Duplicate")
    }
}

private struct FakeSymbols: SymbolSearchServicing {
    let known: [String]
    func search(market: WatchlistMarket, query: String, type: String?) async throws -> [SymbolMatch] {
        known.filter { $0.localizedCaseInsensitiveContains(query) }.map { SymbolMatch(symbol: $0, name: $0) }
    }
}

@MainActor
struct SaveToWatchlistTests {
    private let stock = StockRef(market: .india, symbol: "CCC", name: "Gamma Ltd")

    @Test func marksTheListsThatHoldItAndSavesToAnother() async throws {
        let two = #"[{"id":4,"name":"Ideas","market":"India","currency":"INR","isFavorite":false,"items":[{"id":1,"symbol":"CCC.NS","name":"Gamma","isFavorite":false}]},{"id":5,"name":"Core","market":"India","currency":"INR","isFavorite":false,"items":[]}]"#
        let saved = #"[{"id":9,"symbol":"CCC","name":"Gamma Ltd","isFavorite":false}]"#
        let transport = StubTransport([reply(two), reply(saved)])
        let model = SaveToWatchlistModel(stock: stock, watchlists: service(transport), symbols: FakeSymbols(known: ["CCC"]))
        await model.load()
        #expect(model.state == .loaded && model.warning == nil)
        #expect(model.lists.map { model.holds($0) } == [true, false])

        await model.add(to: model.lists[0])
        #expect(transport.requests.count == 1, "a list that holds it is not sent again")
        await model.add(to: model.lists[1])
        let post = try #require(transport.requests.last)
        #expect(post.httpMethod == "POST" && post.url?.path == "/api/v1/watchlists/india/5/items")
        #expect(model.lists.map { model.holds($0) } == [true, true])
        #expect(model.note == "CCC added to Core." && model.addedTo == ["Core"])
    }

    @Test func warnsAboutAnUnknownTickerAndReportsAFailedSave() async {
        let one = #"[{"id":5,"name":"Core","market":"India","currency":"INR","isFavorite":false,"items":[]}]"#
        let transport = StubTransport([reply(one), reply("{}", status: 500)])
        let model = SaveToWatchlistModel(stock: stock, watchlists: service(transport), symbols: FakeSymbols(known: ["ZZZ"]))
        await model.load()
        #expect(model.warning?.contains("not in the NSE symbol list") == true)
        await model.add(to: model.lists[0])
        #expect(!model.holds(model.lists[0]) && model.note?.hasPrefix("CCC was not added to Core.") == true)
        #expect(model.addedTo.isEmpty)
    }

    @Test func ticksSeveralListsAndSavesThemTogether() async throws {
        let three = #"[{"id":4,"name":"Ideas","market":"India","currency":"INR","isFavorite":false,"items":[{"id":1,"symbol":"CCC.NS","name":"Gamma","isFavorite":false}]},{"id":5,"name":"Core","market":"India","currency":"INR","isFavorite":false,"items":[]},{"id":6,"name":"Income","market":"India","currency":"INR","isFavorite":false,"items":[]}]"#
        let saved = #"[{"id":9,"symbol":"CCC","name":"Gamma Ltd","isFavorite":false}]"#
        let transport = StubTransport([reply(three), reply(saved), reply("{}", status: 500)])
        let model = SaveToWatchlistModel(stock: stock, watchlists: service(transport))
        await model.load()
        model.query = "  COR "
        #expect(model.shown.map(\.name) == ["Core"])
        model.query = ""
        model.toggle(model.lists[0])
        #expect(model.selected.isEmpty, "a list that holds it cannot be ticked")
        model.toggle(model.lists[1]); model.toggle(model.lists[2])
        model.toggle(model.lists[2]); model.toggle(model.lists[2])
        #expect(model.selected == [5, 6])
        await model.saveSelected()
        #expect(transport.requests.count == 3 && model.addedTo == ["Core"])
        #expect(model.selected == [6], "the list that failed stays ticked")
        #expect(model.note?.contains("added to Core.") == true && model.note?.contains("was not added to Income.") == true)
    }

    @Test func aFailedLoadIsReported() async {
        let model = SaveToWatchlistModel(stock: stock, watchlists: service(StubTransport(json: "{}", status: 500)))
        await model.load()
        guard case .failed = model.state else { Issue.record("expected a failure"); return }
    }
}

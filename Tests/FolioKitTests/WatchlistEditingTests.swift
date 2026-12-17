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
        _ = try await watchlists.exportCSV(market: .india)

        let sent = transport.requests.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")?\($0.url?.query ?? "")" }
        #expect(sent == ["POST /api/v1/watchlists/india/4/items?userId=1",
                         "DELETE /api/v1/watchlists/india/4/items/M&M?userId=1",
                         "PUT /api/v1/watchlists/us/favorite-symbols/AAA?userId=1",
                         "PATCH /api/v1/watchlists/4/favorite?userId=1",
                         "GET /api/v1/watchlists/export?market=India&userId=1"])
        #expect((transport.requests[0].httpBody?.count ?? 0) < 220)
        #expect(list.holds("bbb") && !list.holds("AAA"))
    }

    @Test func importSendsTheFileAndSaysWhatHappened() async throws {
        let transport = StubTransport(json: #"{"watchlistsCreated":1,"watchlistsUpdated":2,"itemsCreated":3,"itemsSkipped":1,"itemsInvalid":0,"watchlistNames":["A"]}"#)
        let summary = try await service(transport).importCSV(market: .us, fileName: "a\".csv", contents: Data("A\nAAA\n".utf8))
        #expect(summary.message == "Imported: 1 new watchlist, 2 existing watchlists updated; 3 symbols added, 1 already present.")
        let request = try #require(transport.requests.first)
        #expect(request.url?.query == "market=USA&userId=1")
        #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
        let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains("name=\"file\"; filename=\"a.csv\"") && body.contains("A\nAAA\n"))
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

    @Test func tooLargeAFileIsNotSent() async {
        let model = await model([])
        await model.importCSV(fileName: "big.csv", contents: Data(count: 5 * 1024 * 1024 + 1))
        #expect(model.actionMessage == "CSV files must be 5 MB or smaller.")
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

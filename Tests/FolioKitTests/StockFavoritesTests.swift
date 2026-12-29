import Foundation
import Testing
@testable import FolioKit

private func client(_ transport: StubTransport) -> APIClient {
    APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
}

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private let listsJSON = """
[{"id":5,"name":"Core","market":"INDIA","currency":"INR","isFavorite":false,
  "items":[{"id":1,"symbol":"ALPHA","name":"Alpha","isFavorite":false}]}]
"""

@MainActor
struct StockFavoritesTests {
    private let alpha = StockRef(market: .india, symbol: "ALPHA", name: "Alpha")
    private let beta = StockRef(market: .india, symbol: "BETA", name: "Beta")

    @Test func aStarIsSavedAndPutBackWhenThatFails() async {
        let transport = StubTransport([reply(listsJSON), reply("", status: 204), reply("{}", status: 500)])
        let service = WatchlistsService(client: client(transport))
        let favorites = StockFavorites()
        #expect(await favorites.toggle(alpha, with: service) == .saved)
        #expect(favorites.isFavorite(alpha))
        #expect(transport.requests.last?.url?.path == "/api/v1/watchlists/india/favorite-symbols/ALPHA")
        guard case .failed = await favorites.toggle(alpha, with: service) else { Issue.record("expected a failure"); return }
        #expect(favorites.isFavorite(alpha))
        favorites.reset()
        #expect(!favorites.isFavorite(alpha))
    }

    @Test func aStockInNoListAsksForOneAndNothingIsSent() async {
        let transport = StubTransport([reply(listsJSON)])
        #expect(await StockFavorites().toggle(beta, with: WatchlistsService(client: client(transport))) == .needsWatchlist)
        #expect(transport.requests.count == 1)
    }

    @Test func savingToAListAfterAStarAlsoMarksTheStock() async {
        let transport = StubTransport([reply(listsJSON), reply(#"[{"id":2,"symbol":"BETA","name":"Beta","isFavorite":false}]"#), reply("", status: 204)])
        let model = SaveToWatchlistModel(stock: beta, watchlists: WatchlistsService(client: client(transport)), starsStock: true)
        await model.load()
        model.toggle(model.lists[0])
        await model.saveSelected()
        #expect(transport.requests.last?.url?.path == "/api/v1/watchlists/india/favorite-symbols/BETA")
        #expect(model.note == "BETA added to Core. It is a favorite now.")
    }
}

@MainActor
struct ResearchListToolsTests {
    @Test func industriesAndTheirAnalysesHaveTheirOwnAddress() async throws {
        let transport = StubTransport([reply(#"[{"id":3,"name":"Chips","description":null,"builtIn":true,"savedProviders":[],"lastGeneratedAt":null}]"#),
                                       reply(#"{"analyses":[],"pending":[]}"#)])
        let industries = try await SectorsService(client: client(transport)).industries(market: .us, sectorID: 9)
        #expect(industries.map(\.name) == ["Chips"])
        _ = try await AnalysisService(client: client(transport)).saved(.industry(id: 3, sectorID: 9, name: "Chips", market: .us))
        #expect(transport.requests.map { $0.url?.path } == ["/api/research/sectors/9/industries", "/api/research/sectors/9/industries/3/analyses"])
    }

    @Test func fundsAreMovedWithinACategory() async throws {
        let funds = #"{"funds":[{"schemeCode":"1","name":"One"},{"schemeCode":"2","name":"Two"},{"schemeCode":"3","name":"Three"}],"total":3}"#
        let transport = StubTransport([reply(funds), reply("{}"), reply("{}", status: 500)])
        let service = MutualFundService(client: client(transport))
        let model = OwnFundOrderModel(category: FundCategory(key: "a", name: "A", fundCount: 3), service: service)
        await model.load(order: ["3"])
        #expect(model.funds.map(\.schemeCode) == ["3", "1", "2"])
        #expect(await model.move(from: [2], to: 0) == ["2", "3", "1"])
        let put = try #require(transport.requests.last)
        #expect(put.url?.path == "/api/v1/users/1/mutual-fund-order/categories/a")
        #expect(String(decoding: put.httpBody ?? Data(), as: UTF8.self) == #"{"schemeCodes":["2","3","1"]}"#)
        #expect(await model.move(from: [0], to: 3) == nil)
        #expect(model.funds.map(\.schemeCode) == ["2", "3", "1"] && model.message != nil)
    }

    @Test func aCoinNeedsATickerAndAGroup() async {
        let transport = StubTransport([reply(#"{"id":1}"#, status: 201)])
        let group = CryptoGroup(id: 7, name: "Layer 1", coinIds: [])
        let form = CryptoFormModel(kind: .coin, groups: [group], service: CryptoCatalogService(client: client(transport)))
        #expect(await form.save() == false && form.error == "Enter the coin's ticker.")
        form.symbol = " btc "
        #expect(await form.save() == false && form.error == "Tick at least one group.")
        form.toggle(group)
        #expect(await form.save() && transport.requests.count == 1)
        let body = String(decoding: transport.requests[0].httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains(#""symbol":"BTC""#) && body.contains(#""categoryIds":[7]"#))
    }

    @Test func rowsWithoutTheFigureComeLast() {
        let stocks = [ScreenerStock(symbol: "A", name: ""), ScreenerStock(symbol: "B", name: "", peRatio: 20), ScreenerStock(symbol: "C", name: "", peRatio: -3),
                      ScreenerStock(symbol: "D", name: "", peRatio: 9)]
        #expect(ScreenerSort.pe.arrange(stocks).map(\.symbol) == ["D", "B", "A", "C"])
        #expect(ScreenerSort.found.arrange(stocks) == stocks)
        let ipos = [IpoListing(id: "1", name: "Small", status: "open", offerSize: 5), IpoListing(id: "2", name: "Big", status: "open", offerSize: 50)]
        #expect(IpoSort.size.arrange(ipos).map(\.name) == ["Big", "Small"])
    }
}

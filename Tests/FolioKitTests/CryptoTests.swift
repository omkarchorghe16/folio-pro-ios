import Foundation
import Testing
@testable import FolioKit

private let catalogJSON = """
{"categories":[{"id":7,"name":"Layer 1","sortOrder":1,"coinIds":[1,9],"favorite":false}],
 "coins":[{"id":1,"symbol":"AAA","name":"Alpha","favorite":false}]}
"""

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func client(_ transport: StubTransport) -> APIClient {
    APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
}

@MainActor
struct CryptoViewModelTests {
    private func model(_ replies: [StubTransport.Reply]) async -> (CryptoViewModel, StubTransport) {
        let transport = StubTransport([reply(catalogJSON)] + replies)
        let model = CryptoViewModel(service: CryptoCatalogService(client: client(transport)))
        await model.load()
        return (model, transport)
    }

    @Test func favoriteCoinsAreListedOnTopAndFollowTheFilter() async {
        let (model, _) = await model([reply("", status: 204)])
        #expect(model.favoriteCoins.isEmpty)
        await model.toggleFavorite(coin: model.catalog.coins[0])
        model.query = "alp"
        #expect(model.favoriteCoins.map(\.symbol) == ["AAA"])
        model.query = "zz"
        #expect(model.favoriteCoins.isEmpty)
    }

    @Test func showsGroupsAndFiltersByCoin() async {
        let (model, transport) = await model([])
        #expect(model.coins(in: model.shownGroups[0]).map(\.title) == ["Alpha"])
        model.query = "alp"
        #expect(model.otherGroups.count == 1 && model.favoriteGroups.isEmpty)
        model.query = "zz"
        #expect(model.shownGroups.isEmpty)
        #expect(transport.requests[0].url?.absoluteString == "http://mac.local:8090/api/v1/crypto-catalog?userId=1")
    }

    @Test func draggingGroupsAndCoinsSavesTheirOrderAndAFailurePutsItBack() async throws {
        let two = """
        {"categories":[{"id":7,"name":"Layer 1","coinIds":[1,2,3],"favorite":false},{"id":8,"name":"DeFi","coinIds":[],"favorite":false}],
         "coins":[{"id":1,"symbol":"AAA","favorite":false},{"id":2,"symbol":"BBB","favorite":false},{"id":3,"symbol":"CCC","favorite":false}]}
        """
        let transport = StubTransport([reply(two), reply("", status: 204), reply("", status: 204), reply("{}", status: 500)])
        let model = CryptoViewModel(service: CryptoCatalogService(client: client(transport)))
        await model.load()
        await model.moveGroups(favorites: false, from: [1], to: 0)
        #expect(model.otherGroups.map(\.id) == [8, 7])
        let groups = try #require(transport.requests.last)
        #expect(groups.url?.path == "/api/v1/crypto-catalog/category-order" && groups.url?.query == "userId=1")
        #expect(String(decoding: groups.httpBody ?? Data(), as: UTF8.self) == #"{"categoryIds":[8,7]}"#)

        await model.moveCoins(in: try #require(model.group(7)), from: [2], to: 0)
        #expect(model.group(7)?.coinIds == [3, 1, 2])
        #expect(transport.requests.last?.url?.path == "/api/v1/crypto-catalog/categories/7/coin-order")
        await model.moveCoins(in: try #require(model.group(7)), from: [0], to: 3)
        #expect(model.group(7)?.coinIds == [3, 1, 2] && model.message?.hasPrefix("The order was not saved.") == true)
    }

    @Test func favoritesAreSavedOrPutBack() async {
        let (saved, sent) = await model([reply("", status: 204)])
        await saved.toggleFavorite(group: saved.catalog.categories[0])
        #expect(saved.favoriteGroups.count == 1)
        #expect(sent.requests.last?.url?.path == "/api/v1/crypto-catalog/category-favorites/7")

        let (failed, asked) = await model([reply("{}", status: 500)])
        await failed.toggleFavorite(coin: failed.catalog.coins[0])
        #expect(!failed.catalog.coins[0].favorite && failed.message != nil)
        #expect(asked.requests.last?.url?.path == "/api/v1/crypto-catalog/coin-favorites/1")
    }

    @Test func aFailedLoadAndTheDemoData() async throws {
        let model = CryptoViewModel(service: CryptoCatalogService(client: client(StubTransport(json: "{}", status: 500))))
        await model.load()
        guard case .failed = model.state else { Issue.record("expected failure"); return }
        #expect(try await DemoCryptoCatalogService().catalog().coins.count == 3)
    }
}

struct CryptoAnalysisTests {
    @Test func coinsAndGroupsSayWhatTheyAre() async throws {
        let transport = StubTransport(json: #"{"analyses":[],"pending":[]}"#)
        let service = AnalysisService(client: client(transport))
        let coin = AnalysisSubject.coin(name: "Alpha", symbol: "AAA")
        let group = AnalysisSubject.coinGroup(name: "Layer 1", symbols: ["AAA"])
        _ = try await service.saved(coin)
        _ = try await service.generate(group)

        let query = transport.requests[0].url?.query ?? ""
        #expect(query.contains("kind=COIN") && query.contains("name=Alpha") && query.contains("symbol=AAA"))
        #expect(transport.requests[1].url?.absoluteString == "http://mac.local:8090/api/crypto/analysis?provider=AUTO")
        let body = String(decoding: transport.requests[1].httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains(#""kind":"GROUP""#) && body.contains(#""symbols":["AAA"]"#))
        #expect(coin.title == "Alpha" && group.title == "Layer 1")
    }

    @Test func noLineOpensAStock() throws {
        let content = try JSONDecoder().decode(JSONValue.self, from: Data("""
        {"summary":"S","useCases":["Payments"],"verdict":{"maturity":"ESTABLISHED"},
         "competitors":[{"name":"Beta","symbol":"BBB"}],"coins":[{"name":"Alpha","symbol":"AAA"}]}
        """.utf8))
        let sections = AnalysisReport.crypto(content)
        #expect(sections.map(\.title) == ["Summary", "Uses", "Verdict", "Coins to know", "Competitors"])
        #expect(sections.flatMap(\.lines).allSatisfy { $0.symbol == nil })
    }
}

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

    @Test func showsGroupsAndFiltersByCoin() async {
        let (model, transport) = await model([])
        #expect(model.coins(in: model.shownGroups[0]).map(\.title) == ["Alpha"])
        model.query = "alp"
        #expect(model.otherGroups.count == 1 && model.favoriteGroups.isEmpty)
        model.query = "zz"
        #expect(model.shownGroups.isEmpty)
        #expect(transport.requests[0].url?.absoluteString == "http://mac.local:8090/api/v1/crypto-catalog?userId=1")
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
        _ = try await service.generate(group, choice: .gemini)

        let query = transport.requests[0].url?.query ?? ""
        #expect(query.contains("kind=COIN") && query.contains("name=Alpha") && query.contains("symbol=AAA"))
        #expect(transport.requests[1].url?.absoluteString == "http://mac.local:8090/api/crypto/analysis?provider=GEMINI")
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

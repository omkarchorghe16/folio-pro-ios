import Foundation
import Testing
@testable import FolioKit

private let catalogJSON = """
{"market":"US","categories":[{"id":7,"kind":"TYPE","name":"Gold","sortOrder":1,"etfIds":[1,2,9],"favorite":false},
 {"id":8,"kind":"SECTOR","name":"Banks","sortOrder":1,"etfIds":[],"favorite":false}],
 "etfs":[{"id":1,"symbol":"AAA","favorite":false},{"id":2,"symbol":"BBB","favorite":true}]}
"""

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func client(_ transport: StubTransport) -> APIClient {
    APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
}

@MainActor
struct EtfViewModelTests {
    private func model(_ replies: [StubTransport.Reply]) async -> (EtfViewModel, StubTransport) {
        let transport = StubTransport([reply(catalogJSON)] + replies)
        let model = EtfViewModel(service: EtfCatalogService(client: client(transport)),
                                 marketData: DemoMarketDataService(), repollDelay: .zero)
        await model.load()
        return (model, transport)
    }

    @Test func showsTypesOnlyAndFiltersByTicker() async {
        let (model, transport) = await model([])
        #expect(model.shownTypes.map(\.name) == ["Gold"])
        #expect(model.etfs(in: model.shownTypes[0]).map(\.symbol) == ["AAA", "BBB"])
        model.query = "bb"
        #expect(model.otherTypes.count == 1)
        model.query = "zz"
        #expect(model.shownTypes.isEmpty)
        #expect(transport.requests[0].url?.absoluteString == "http://mac.local:8090/api/v1/etf-catalog/us?userId=1")
        await model.loadPrices(of: model.catalog.categories[0])
        #expect(model.quotes["AAA"]?.price == 100 && !model.isUpdatingPrices)
    }

    @Test func favoriteEtfsAreListedOnTopAndFollowTheFilter() async {
        let (model, _) = await model([reply("", status: 204)])
        #expect(model.favoriteEtfs.map(\.symbol) == ["BBB"])
        await model.toggleFavorite(etf: model.catalog.etfs[0])
        #expect(model.favoriteEtfs.map(\.symbol) == ["AAA", "BBB"])
        model.query = "aa"
        #expect(model.favoriteEtfs.map(\.symbol) == ["AAA"])
    }

    @Test func favoritesAreSavedOrPutBack() async {
        let (saved, transport) = await model([reply("", status: 204)])
        await saved.toggleFavorite(type: saved.shownTypes[0])
        #expect(saved.favoriteTypes.count == 1)
        #expect(transport.requests.last?.url?.path == "/api/v1/etf-catalog/us/category-favorites/7")

        let (failed, sent) = await model([reply("{}", status: 500)])
        await failed.toggleFavorite(etf: failed.catalog.etfs[0])
        #expect(!failed.catalog.etfs[0].favorite && failed.message?.hasPrefix("The favorite was not saved.") == true)
        #expect(sent.requests.last?.httpMethod == "PUT")
        #expect(sent.requests.last?.url?.path == "/api/v1/etf-catalog/us/favorites/1")
    }

    @Test func draggingTypesAndEtfsSavesTheirOrderAndAFailurePutsItBack() async throws {
        let two = """
        {"market":"US","categories":[{"id":7,"kind":"TYPE","name":"Gold","etfIds":[1,2,9],"favorite":false},
         {"id":8,"kind":"SECTOR","name":"Banks","etfIds":[],"favorite":false},
         {"id":9,"kind":"TYPE","name":"Bonds","etfIds":[],"favorite":false}],
         "etfs":[{"id":1,"symbol":"AAA","favorite":false},{"id":2,"symbol":"BBB","favorite":false}]}
        """
        let transport = StubTransport([reply(two), reply("", status: 204), reply("", status: 204), reply("{}", status: 500)])
        let model = EtfViewModel(service: EtfCatalogService(client: client(transport)), marketData: DemoMarketDataService(), repollDelay: .zero)
        await model.load()
        await model.moveTypes(favorites: false, from: [1], to: 0)
        #expect(model.otherTypes.map(\.id) == [9, 7])
        let types = try #require(transport.requests.last)
        #expect(types.url?.path == "/api/v1/etf-catalog/us/category-order")
        let sent = try JSONDecoder().decode([String: JSONValue].self, from: try #require(types.httpBody))
        #expect(sent["kind"] == .string("TYPE") && sent["categoryIds"] == .array([.number(9), .number(7)]))

        let gold = try #require(model.type(7))
        await model.moveEtfs(in: gold, from: [2], to: 0)
        #expect(model.type(7)?.etfIds == [9, 1, 2])
        #expect(transport.requests.last?.url?.path == "/api/v1/etf-catalog/us/categories/7/etf-order")
        await model.moveEtfs(in: try #require(model.type(7)), from: [0], to: 3)
        #expect(model.type(7)?.etfIds == [9, 1, 2] && model.message?.hasPrefix("The order was not saved.") == true)
    }

    @Test func aFailedLoadAndTheDemoData() async throws {
        let model = EtfViewModel(service: EtfCatalogService(client: client(StubTransport(json: "{}", status: 500))),
                                 marketData: DemoMarketDataService())
        await model.load()
        guard case .failed = model.state else { Issue.record("expected failure"); return }
        #expect(try await DemoEtfCatalogService().catalog(market: .india).categories.count == 2)
    }
}

struct EtfAnalysisTests {
    private let answer = #"{"analyses":[],"pending":[],"failures":[]}"#

    @Test func etfAndTypeAnalysesUseTheirOwnPaths() async throws {
        let transport = StubTransport(json: answer)
        let service = AnalysisService(client: client(transport))
        let etf = AnalysisSubject.etf(StockRef(market: .india, symbol: "AAA", name: "Alpha"), types: ["Gold"])
        let type = AnalysisSubject.etfType(name: "Gold", market: .us, symbols: ["AAA"])
        _ = try await service.saved(etf)
        _ = try await service.saved(type)
        _ = try await service.generate(etf)
        _ = try await service.generate(type)

        let urls = transport.requests.map { "\($0.url?.path ?? "")?\($0.url?.query ?? "")" }
        #expect(urls == ["/api/etfs/india/analysis?symbol=AAA", "/api/etf-types/us/analysis?name=Gold",
                         "/api/etfs/india/analysis?provider=AUTO", "/api/etf-types/us/analysis?provider=AUTO"])
        let body = String(decoding: transport.requests[2].httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains(#""types":["Gold"]"#))
        #expect(String(decoding: transport.requests[3].httpBody ?? Data(), as: UTF8.self).contains(#""symbols":["AAA"]"#))
        #expect(type.title == "Gold" && etf.market == .india)
    }

    @Test func reportsKeepTheirParts() throws {
        func json(_ text: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }
        let etf = AnalysisReport.etf(try json(#"{"summary":"S","holdings":[{"name":"A","symbol":"AAA","weightPercent":5}],"verdict":{"cost":"LOW"}}"#))
        #expect(etf.map(\.title) == ["Summary", "Verdict", "Holdings"])
        #expect(etf[2].lines[0].symbol == "AAA")
        let type = AnalysisReport.etfType(try json("""
        {"usedFor":["Hedge"],"calendarYears":[{"year":2025,"percent":8}],"performance":{"returns":[{"period":"1Y","categoryPercent":9}]},
         "costs":{"expenseRatio":"0.1%"},"bestEtfs":[{"name":"A","symbol":"AAA","reason":"Cheap"}]}
        """))
        #expect(type.map(\.title) == ["Used for", "Costs", "Stronger ETFs", "Performance"])
        #expect(type[3].lines.map(\.text) == ["8%", "Category 9%"])
    }
}

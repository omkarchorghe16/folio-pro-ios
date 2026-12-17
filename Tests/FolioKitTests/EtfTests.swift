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
        _ = try await service.generate(etf, choice: .groq)
        _ = try await service.generate(type, choice: .auto)

        let urls = transport.requests.map { "\($0.url?.path ?? "")?\($0.url?.query ?? "")" }
        #expect(urls == ["/api/etfs/india/analysis?symbol=AAA", "/api/etf-types/us/analysis?name=Gold",
                         "/api/etfs/india/analysis?provider=GROQ", "/api/etf-types/us/analysis?provider=AUTO"])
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
        #expect(type.map(\.title) == ["Used for", "Performance", "Costs", "Stronger ETFs"])
        #expect(type[1].lines.map(\.text) == ["8%", "Category 9%"])
    }
}

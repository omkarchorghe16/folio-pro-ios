import Foundation
import Testing
@testable import FolioKit

private let groupsJSON = """
{"groups":[{"name":"Equity","fundCount":3,"categories":[{"key":"a","name":"A","fundCount":1},{"key":"b","name":"B","fundCount":2}]}],
 "fundCount":3,"dataAsOf":"2026-12-13"}
"""
private let prefsJSON = #"{"favoriteFunds":["1"],"favoriteCategories":["a"],"categoryOrder":["b"],"fundOrders":{}}"#
private let pageJSON = #"{"funds":[{"schemeCode":"1","name":"Fund one","return1y":null}],"page":0,"size":30,"total":2}"#

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func service(_ transport: StubTransport) -> MutualFundService {
    MutualFundService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
}

@MainActor
struct MutualFundViewModelTests {
    private func model(_ replies: [StubTransport.Reply]) async -> (MutualFundsViewModel, StubTransport) {
        let transport = StubTransport([reply(groupsJSON), reply(prefsJSON), reply(pageJSON)] + replies)
        let model = MutualFundsViewModel(service: service(transport))
        await model.load()
        return (model, transport)
    }

    @Test func showsFavoritesAndTheSavedCategoryOrder() async {
        let (model, transport) = await model([])
        #expect(model.groups[0].categories.map(\.key) == ["b", "a"])
        #expect(model.favoriteCategories.map(\.key) == ["a"] && model.favoriteFunds.map(\.name) == ["Fund one"])
        #expect(transport.requests[2].url?.query?.contains("codes=1") == true)
    }

    @Test func draggingCategoriesSavesTheOrderAndAFailurePutsItBack() async throws {
        let (model, transport) = await model([reply("", status: 204), reply("{}", status: 500)])
        #expect(model.groups[0].categories.map(\.key) == ["b", "a"])
        await model.moveCategories(in: "Equity", from: [1], to: 0)
        #expect(model.groups[0].categories.map(\.key) == ["a", "b"])
        let put = try #require(transport.requests.last)
        #expect(put.httpMethod == "PUT" && put.url?.path == "/api/v1/users/1/mutual-fund-order/categories")
        #expect(String(decoding: put.httpBody ?? Data(), as: UTF8.self) == #"{"categoryKeys":["a","b"]}"#)
        await model.moveCategories(in: "Equity", from: [0], to: 2)
        #expect(model.groups[0].categories.map(\.key) == ["a", "b"] && model.message?.hasPrefix("The order was not saved.") == true)
    }

    @Test func searchNeedsTwoLettersAndSaysWhenThereAreMore() async {
        let (model, transport) = await model([reply(pageJSON)])
        model.query = "f"
        await model.search()
        #expect(transport.requests.count == 3)
        model.query = "fu"
        await model.search()
        #expect(model.matches.count == 1 && model.searchNote == "Showing 1 of 2. Type more to narrow.")
    }

    @Test func aFavoriteThatCannotBeSavedIsPutBack() async {
        let (model, transport) = await model([reply("{}", status: 500)])
        await model.toggleFavorite(category: model.catalog.groups[0].categories[1])
        #expect(model.preferences.favoriteCategories == ["a"] && model.message != nil)
        #expect(transport.requests.last?.url?.path == "/api/v1/users/1/favorite-mutual-fund-categories/b")
    }

    @Test func aCategoryLoadsPageByPageAndSorts() async {
        let transport = StubTransport([reply(pageJSON), reply("{}", status: 500), reply(pageJSON), reply(pageJSON)])
        let list = FundListViewModel(category: FundCategory(key: "a", name: "A", fundCount: 2), service: service(transport))
        await list.load()
        #expect(list.hasMore)
        await list.loadMore()
        #expect(list.errorText != nil && list.funds.count == 1)
        await list.loadMore()
        #expect(list.funds.count == 2 && !list.hasMore)
        #expect(transport.requests[2].url?.query?.contains("page=1") == true)
        await list.select(sort: .expense)
        #expect(transport.requests[3].url?.query?.contains("ascending=true") == true)
    }

    @Test func aFailedCatalogIsReported() async {
        let model = MutualFundsViewModel(service: service(StubTransport(json: "{}", status: 500)))
        await model.load()
        guard case .failed = model.state else { Issue.record("expected failure"); return }
    }
}

struct MutualFundDetailTests {
    @Test func onlyKnownFactsAreShown() async throws {
        let detail = try await DemoMutualFundService().fund(code: "D1")
        #expect(detail.sections.map(\.title) == ["Returns", "Facts", "Top holdings", "Sectors"])
        #expect(detail.sections[1].figures.map(\.label) == ["NAV", "Fund size", "Expense ratio"] && detail.sections[1].figures[1].value == "₹1,200 Cr")
        #expect(detail.sections[2].figures[0] == StockFigure(label: "1. Gamma Ltd", value: "8.00%"))
    }

    @Test func analysesAreAskedByKey() async throws {
        let transport = StubTransport(json: #"{"analyses":[],"pending":[]}"#)
        let analyses = AnalysisService(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport))
        _ = try await analyses.saved(.fund(code: "120503", name: "F"))
        _ = try await analyses.generate(.fundCategory(key: "equity-elss", name: "ELSS"))
        let query = transport.requests[0].url?.query ?? ""
        #expect(query.contains("kind=FUND") && query.contains("key=120503"))
        let second = transport.requests[1].url?.query ?? ""
        #expect(second.contains("kind=CATEGORY") && second.contains("key=equity-elss") && second.contains("provider=AUTO"))
        let report = AnalysisReport.mutualFund(try JSONDecoder().decode(JSONValue.self,
            from: Data(#"{"summary":"S","funds":[{"name":"F","amc":"H"}]}"#.utf8)))
        #expect(report.map(\.title) == ["Summary", "Funds to know"])
    }
}

@MainActor
struct FundHouseTests {
    private let housesJSON = #"[{"code":"PPFAS","name":"PPFAS Mutual Fund","aumCrore":150000,"rank":7,"fundCount":6},{"code":"X","name":"Other"}]"#
    private let topJSON = #"[{"schemeCode":"9","name":"Biggest fund","aumCrore":130000}]"#

    @Test func readsTheTopFundsAndTheFundHouses() async throws {
        let transport = StubTransport(byPath: [
            "/api/mutual-funds/top-funds": reply(topJSON), "/api/mutual-funds/amcs": reply(housesJSON),
        ])
        let top = TopFundsViewModel(service: service(transport))
        await top.load()
        #expect(top.funds.map(\.name) == ["Biggest fund"])
        #expect(top.houses.map(\.name) == ["PPFAS Mutual Fund", "Other"] && top.houses[1].fundCount == 0)
        let paths = transport.requests.compactMap { $0.url?.path }
        #expect(Set(paths) == ["/api/mutual-funds/top-funds", "/api/mutual-funds/amcs"])
        #expect(transport.requests.allSatisfy { $0.httpMethod == "GET" })
    }

    @Test func aFundHouseListsItsFundsPageByPage() async {
        let transport = StubTransport([reply(pageJSON), reply(pageJSON)])
        let list = FundListViewModel(house: FundHouse(code: "PPFAS", name: "PPFAS Mutual Fund"), service: service(transport))
        #expect(list.title == "PPFAS Mutual Fund" && list.category == nil)
        await list.load()
        await list.loadMore()
        let query = transport.requests[0].url?.query ?? ""
        #expect(query.contains("amc=PPFAS") && query.contains("sort=AUM") && !query.contains("category"))
        #expect(transport.requests[1].url?.query?.contains("page=1") == true)
    }

    @Test func aFailedLoadIsShownNotThrown() async {
        let top = TopFundsViewModel(service: service(StubTransport(json: "{}", status: 500)))
        await top.load()
        #expect(top.errorText != nil && top.funds.isEmpty)
    }
}

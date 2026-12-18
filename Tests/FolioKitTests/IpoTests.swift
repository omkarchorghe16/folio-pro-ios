import Foundation
import Testing
@testable import FolioKit

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func client(_ transport: StubTransport) -> APIClient {
    APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
}

private let usJSON = """
[{"id":"A","symbol":"A","name":"Early","status":"priced","date":"2026-12-01"},
 {"id":"B","symbol":"B","name":"Late","status":"priced","date":"2026-12-09"},
 {"id":"C","name":"Undated","status":"priced"}]
"""
private let noIds = #"{"ipoIds":[]}"#

private let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 15))!

struct IpoViewTests {
    @Test func wordsSortingAndOrder() {
        func ipo(_ status: String, _ date: String?, end: String? = nil) -> IpoListing {
            IpoListing(id: date ?? "none", name: "x", status: status, date: date, endDate: end)
        }
        #expect(IpoView.timing(ipo("expected", "2026-12-17"), today: today) == "Pricing expected tomorrow")
        #expect(IpoView.timing(ipo("open", "2026-12-14", end: "2026-12-18"), today: today) == "Bidding closes in 2 days")
        #expect(IpoView.timing(ipo("closed", nil, end: "2026-12-15"), today: today) == "Bidding closed yesterday")
        #expect(IpoView.timing(ipo("upcoming", nil), today: today) == "Dates to be announced")
        let rows = [ipo("open", nil), ipo("open", "2026-12-20"), ipo("open", "2026-12-18")]
        #expect(IpoView.arranged(rows, status: "open", order: []).map(\.id) == ["2026-12-18", "2026-12-20", "none"])
        #expect(IpoView.arranged(rows, status: "open", order: ["none"]).first?.id == "none")
    }

    @Test func factsAndOnlyWebLinks() {
        let ipo = IpoListing(id: "i", name: "Foods", status: "listed", priceLow: 71, priceHigh: 75, offerSize: 180_000_000)
        var detail = IpoDetail()
        detail.lotSize = 100
        detail.currentPrice = 90
        detail.rhpUrl = "https://example.com/rhp"
        detail.website = "javascript:alert(1)"
        let facts = IpoView.facts(ipo, detail: detail, market: .india)
        #expect(facts.first { $0.label == "Offer size" }?.value == "₹18.00 Cr")
        #expect(facts.first { $0.label == "Since issue price" }?.value == PriceFormat.percent(20))
        #expect(facts.contains { $0.label == "Minimum investment" })
        #expect(IpoView.links(detail).map(\.name) == ["Prospectus (RHP)"])
    }
}

@MainActor
struct IpoViewModelTests {
    @Test func opensOnAStatusWithRowsNewestFirst() async {
        let transport = StubTransport([reply(usJSON), reply(#"{"ipoIds":["A"]}"#), reply(noIds)])
        let model = IpoViewModel(service: IpoService(client: client(transport)))
        await model.load()
        #expect(model.status == "priced" && model.count("priced") == 3)
        #expect(model.favorites.map(\.id) == ["A"] && model.others.map(\.id) == ["B", "C"])
        model.query = "lat"
        #expect(model.others.map(\.id) == ["B"] && model.favorites.isEmpty)
    }

    @Test func aFavoriteThatCannotBeSavedIsPutBack() async {
        let transport = StubTransport([reply(usJSON), reply(noIds), reply(noIds), reply("{}", status: 500)])
        let model = IpoViewModel(service: IpoService(client: client(transport)))
        await model.load()
        await model.toggleFavorite(model.others[0])
        #expect(model.favorites.isEmpty && model.message != nil)
        #expect(transport.requests.last?.url?.path == "/api/v1/users/1/favorite-ipos/us/B")
    }

    @Test func draggingSavesTheOrderOfTheSectionAndAFailurePutsItBack() async throws {
        let transport = StubTransport([reply(usJSON), reply(noIds), reply(noIds), reply("{}"), reply("{}", status: 500)])
        let model = IpoViewModel(service: IpoService(client: client(transport)))
        await model.load()
        #expect(model.others.map(\.id) == ["B", "A", "C"])
        await model.move(favorites: false, from: [2], to: 0)
        #expect(model.others.map(\.id) == ["C", "B", "A"])
        let put = try #require(transport.requests.last)
        #expect(put.httpMethod == "PUT" && put.url?.path == "/api/v1/users/1/ipo-order/us")
        #expect(String(decoding: put.httpBody ?? Data(), as: UTF8.self).contains(#""ipoIds":["C","B","A"]"#))
        await model.move(favorites: false, from: [0], to: 3)
        #expect(model.others.map(\.id) == ["C", "B", "A"] && model.message?.hasPrefix("The order was not saved.") == true)
        model.query = "x"
        #expect(!model.canReorder)
    }

    @Test func oneFailedIndiaListLeavesTheOthers() async {
        let transport = StubTransport([reply("[]"), reply(noIds), reply(noIds),
                                       reply("{}", status: 500), reply(usJSON), reply("[]"), reply("[]"),
                                       reply(noIds), reply(noIds)])
        let model = IpoViewModel(service: IpoService(client: client(transport)))
        await model.load()
        await model.select(market: .india)
        #expect(model.failures == ["The upcoming IPOs could not be loaded."])
        #expect(model.status == "open" && transport.requests[4].url?.query == "status=open")
    }

    @Test func aUsIpoWithoutDetailsAndItsAnalysis() async throws {
        let transport = StubTransport([reply("", status: 204), reply(#"{"analyses":[],"pending":[]}"#)])
        let ipo = IpoListing(id: "A", symbol: "A", name: "Early", status: "priced")
        #expect(try await IpoService(client: client(transport)).detail(market: .us, ipo: ipo) == nil)
        _ = try await AnalysisService(client: client(transport)).generate(.ipo(market: .us, id: "A", name: "Early"), choice: .auto)
        #expect(transport.requests[1].url?.absoluteString == "http://mac.local:8090/api/ipo/us/A/analysis?provider=AUTO")
        let report = AnalysisReport.ipo(try JSONDecoder().decode(JSONValue.self,
            from: Data(#"{"summary":"S","verdict":{"riskLevel":"HIGH"},"redFlags":["Losses"]}"#.utf8)))
        #expect(report.map(\.title) == ["Summary", "Verdict", "Red flags"])
    }
}

import Foundation
import Testing
@testable import FolioKit

private let today = "2026-12-24"
private let purchasesPath = "/api/v1/users/7/mutual-fund-purchases"
private let salesPath = "/api/v1/users/7/mutual-fund-sales"
private let fundPath = "/api/mutual-funds/funds/1"
private let bought = """
[{"id":2,"userId":7,"schemeCode":"1","fundName":"Saved name","planType":"DIRECT","investmentType":"SIP","purchaseDate":"2026-10-05","sipAmount":1000},
 {"id":1,"userId":7,"schemeCode":"1","fundName":"Saved name","planType":"DIRECT","purchaseDate":"2024-01-10","amount":1000,"units":100}]
"""
private let sold = #"[{"id":5,"userId":7,"schemeCode":"1","fundName":"Saved name","planType":"DIRECT","saleDate":"2026-01-10","units":40,"amount":700}]"#
private let fund = #"{"name":"Sample fund","nav":20,"navDate":"2026-12-23","plans":[]}"#
private let navs = """
{"instalments":[{"date":"2026-10-05","navDate":"2026-10-05","nav":20,"amount":1000,"units":50},
 {"date":"2026-11-05","navDate":"2026-11-05","nav":20,"amount":1000,"units":50}]}
"""

private func reply(_ text: String, _ status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

@MainActor
struct OwnFundsModelTests {
    private func model(_ changes: [String: StubTransport.Reply] = [:]) async -> (OwnFundsModel, StubTransport) {
        let answers = [purchasesPath: reply(bought), salesPath: reply(sold), fundPath: reply(fund), fundPath + "/instalments": reply(navs),
                       purchasesPath + "/1": reply("", 204), salesPath + "/5": reply("", 204)]
        let transport = StubTransport(byPath: answers.merging(changes) { $1 })
        let client = APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
        let model = OwnFundsModel(service: OwnFundsService(client: client, userID: 7), catalog: MutualFundService(client: client, userID: 7), today: today)
        await model.load()
        return (model, transport)
    }

    private func body(_ request: URLRequest?) -> String { String(decoding: request?.httpBody ?? Data(), as: UTF8.self) }

    @Test func valuesWhatIsHeldAndWhatWasSold() async throws {
        let (model, transport) = await model()
        let position = try #require(model.positions.first)
        // 60 of the first units are left and the SIP bought 100: 160 at 20.
        #expect(position.name == "Sample fund" && position.units == 160 && position.currentValue == 3200 && position.invested == 2600)
        #expect(model.totals.gain.profit == 600 && model.monthlySips == 1000 && model.sold[0].gain.profit == 300)
        #expect(model.failedFunds.isEmpty && model.withoutPastNavs.isEmpty && model.totals.notValued == 0)
        let query = transport.requests.first { $0.url?.path.hasSuffix("/instalments") == true }?.url?.query
        #expect(query == "amount=1000&planType=DIRECT&startDate=2026-10-05")
        #expect(model.patterns { FundFormat.money($0) }.count == 5 && transport.requests.allSatisfy { $0.httpMethod == "GET" })
    }

    @Test func showsWhatItCanWhenAPartCannotBeRead() async {
        let (model, _) = await model([salesPath: reply("{}", 500), fundPath: reply("{}", 500), fundPath + "/instalments": reply("{}", 500)])
        #expect(model.state == .loaded && model.salesError != nil && model.failedFunds == ["Saved name"])
        #expect(model.withoutPastNavs == ["Saved name"] && model.totals.currentValue == nil && model.totals.invested == 4000)
        let failed = await self.model([purchasesPath: reply("{}", 500)]).0
        guard case .failed = failed.state else { Issue.record("expected failure"); return }
    }

    @Test func removingAndUndoingWorkOutTheFiguresAgain() async {
        let (model, transport) = await model()
        await model.undo(model.sales[0])
        #expect(model.sold.isEmpty && model.positions[0].units == 200 && transport.requests.last?.httpMethod == "DELETE")
        await model.remove(model.entries[1].purchase)
        #expect(model.entries.map(\.id) == [2] && transport.requests.last?.url?.path == purchasesPath + "/1")
        let (refused, _) = await self.model([salesPath + "/5": reply("{}", 500)])
        await refused.undo(refused.sales[0])
        #expect(refused.sold.count == 1 && refused.actionError?.hasPrefix("The sale could not be undone.") == true)
    }

    @Test func sellsEverythingAtTheNavOfTheDay() async throws {
        let (model, transport) = await model()
        let form = model.saleForm(model.positions[0].plan)
        #expect(form.units == "160" && form.amount == "" && form.preview == "Reading the NAV of that day…" && form.hasRunningSip)
        await form.lookUpNav(pause: .zero)
        #expect(form.amount == "3200" && form.preview.contains("These units cost ₹2,600: a profit of ₹600 (+23.08%)."))
        #expect(!form.hasChanges)
        #expect(await form.save())
        #expect(body(transport.requests.last) == #"{"amount":3200,"fundName":"Sample fund","planType":"DIRECT","saleDate":"2026-12-24","schemeCode":"1","units":160}"#)
    }

    @Test func sellsSomeUnitsAndRefusesTooMany() async {
        let (model, _) = await model()
        let form = model.saleForm(model.positions[0].plan)
        await form.lookUpNav(pause: .zero)
        form.set(isAll: false)
        form.set(units: "10")
        #expect(form.amount == "200")
        form.set(amount: "")
        #expect(form.amount == "", "an emptied amount stays empty")
        form.set(units: "11")
        #expect(form.amount == "220", "and is worked out again for other units")
        form.set(units: "161")
        #expect(await !form.save() && form.error == "You could sell at most 160 units on that day.")
        form.set(saleDate: "2023-01-01")
        #expect(await !form.save() && form.error?.hasPrefix("No units are known") == true)
    }

    @Test func changesASaleWithoutCountingItTwice() async {
        let (model, transport) = await model([salesPath + "/5": reply("{}")])
        let form = model.saleForm(model.plan(of: model.sales[0]), sale: model.sales[0])
        #expect(form.available == 100 && form.units == "40" && form.amount == "700")
        form.set(amount: "710")
        #expect(await form.save() && transport.requests.last?.httpMethod == "PUT")
        #expect(body(transport.requests.last) == #"{"amount":710,"saleDate":"2026-01-10","units":40}"#)
    }

    @Test func recordsALumpSumWithTheNavOfItsDay() async {
        let (model, transport) = await model([purchasesPath: reply(bought)])
        let form = model.purchaseForm(model.positions[0].plan)
        await form.loadPast()
        #expect(form.savedBefore.first == "SIP of ₹1,000 a month since 5 Oct 2026" && !form.hasChanges)
        form.form.amount = "1000"
        #expect(form.preview == "Reading past NAVs…")
        await form.lookUp(pause: .zero)
        #expect(form.preview == "NAV on 5 Oct 2026: ₹20.00. This comes to: ₹1,000 invested, 50 units, average price ₹20.00.")
        form.form.purchaseDate = "2026-12-01"
        #expect(form.preview == "Reading past NAVs…", "the NAV of another day is not used")
        form.form.units = "49.5"
        #expect(form.price == "20.202" && form.hasChanges)
        #expect(await form.save())
        #expect(body(transport.requests.last) == #"{"amount":1000,"fundName":"Sample fund","investmentType":"LUMP_SUM","planType":"DIRECT","#
            + #""purchaseDate":"2026-12-01","schemeCode":"1","units":49.5}"#)
    }

    @Test func aNewSipAmountKeepsThePastAsItIs() async {
        let (model, transport) = await model([purchasesPath + "/2": reply("{}")])
        let form = model.purchaseForm(model.positions[0].plan, saved: model.entries[0].purchase)
        form.form.sipAmount = "2000"
        #expect(form.hasNewSipAmount)
        await form.loadPast()
        #expect(await form.save())
        #expect(body(transport.requests.last) == #"{"amount":2000,"investmentType":"SIP","planType":"DIRECT","purchaseDate":"2026-10-05","#
            + #""sipAmount":2000,"totalsDate":"2026-11-05","units":100}"#)
        form.isFromNext = false
        #expect(await form.save() && !body(transport.requests.last).contains("totalsDate"))
    }

    @Test func aSipWhosePastIsNotKnownAsksForTheTotals() async {
        let (model, _) = await model([fundPath + "/instalments": reply("{}", 500)])
        let form = model.purchaseForm(model.positions[0].plan, saved: model.entries[0].purchase)
        form.form.sipAmount = "2000"
        await form.loadPast()
        #expect(await !form.save() && form.error?.contains("not known yet") == true)
    }

    @Test func theDemoCanBuyAndSell() async throws {
        let service = DemoOwnFundsService()
        let model = OwnFundsModel(service: service, catalog: DemoMutualFundService())
        await model.load()
        #expect(model.positions.map(\.name) == ["Demo Flexi Cap Fund", "Demo Value Fund"] && model.sold.count == 1)
        let form = model.saleForm(model.positions[1].plan)
        await form.lookUpNav(pause: .zero)
        #expect(await form.save())
        let more = model.purchaseForm(model.positions[0].plan)
        more.form.amount = "500"
        #expect(await more.save())
        await model.load()
        #expect(model.positions.count == 1 && model.sold.count == 2 && model.entries.count == 4)
        try await service.update(sale: 1, FundSaleRequest(saleDate: "2026-03-21", units: 10, amount: 200))
        try await service.update(purchase: 3, FundPurchaseRequest(planType: .direct, investmentType: .sip, purchaseDate: "2026-02-05", sipAmount: 10))
        try await service.delete(sale: 1)
        try await service.delete(purchase: 3)
        await model.load()
        #expect(model.sold.count == 1 && model.entries.count == 3)
    }
}

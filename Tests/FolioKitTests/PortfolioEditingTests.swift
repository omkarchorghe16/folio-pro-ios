import Foundation
import Testing
@testable import FolioKit

private let base = URL(string: "http://mac.local:8090")!

private func service(_ transport: StubTransport) -> PortfolioService {
    PortfolioService(client: APIClient(baseURL: base, transport: transport))
}

private func body(_ request: URLRequest?) throws -> String {
    String(decoding: try #require(request?.httpBody), as: UTF8.self)
}

private let monthJSON = """
{"month":"2026-12","saved":true,
 "entries":[{"assetType":"STOCKS","investedAmount":1000.10,"currentValue":1200},
            {"assetType":"GOLD","subAssetType":"COINS","investedAmount":300,"currentValue":310}],
 "assetTypes":[{"assetType":"STOCKS","name":"Stocks","hidden":false},{"assetType":"GOLD","name":"Gold","hidden":false}],
 "subAssetTypes":[{"subAssetType":"COINS","assetType":"GOLD","name":"Coins","hidden":false}]}
"""

struct PortfolioWriteTests {
    @Test func writesGoToTheMarketsPaths() async throws {
        let transport = StubTransport(json: #"{"manualAssetTypes":["ETFS"]}"#)
        let portfolio = service(transport)
        #expect(try await portfolio.setManual(market: .india, assetType: "ETFS", manual: true) == ["ETFS"])
        try await portfolio.createHolding(market: .us, holding: NewHolding(
            symbol: "AAA", name: "Alpha", assetType: "STOCK", quantity: Decimal(string: "1.5"), averageCost: 10, sector: nil))
        try await portfolio.updateHolding(market: .us, id: 7, position: HoldingPosition(quantity: nil, averageCost: 11, sector: "Banks"))
        try await portfolio.deleteHolding(market: .india, id: 7)

        let sent = transport.requests.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" }
        #expect(sent == ["PUT /api/v1/users/1/portfolio-value-sources/India/ETFS", "POST /api/v1/users/1/stock-holdings/US",
                         "PUT /api/v1/users/1/stock-holdings/US/7", "DELETE /api/v1/users/1/stock-holdings/India/7"])
        #expect(try body(transport.requests[1]).contains("\"quantity\":1.5"))
        #expect(try !body(transport.requests[2]).contains("quantity"))
    }

    @Test func symbolSearchLeavesOutUnpriceableUSSymbols() async throws {
        let transport = StubTransport(json: #"[{"symbol":"AAA","name":null,"type":"ETF"},{"symbol":"ABR$D","name":"P","type":"EQUITY"}]"#)
        let found = try await SymbolSearchService(client: APIClient(baseURL: base, transport: transport)).search(market: .us, query: "a")
        #expect(found == [SymbolMatch(symbol: "AAA", name: "AAA", assetType: "ETF")])
        #expect(transport.requests.first?.url?.path == "/api/us/nasdaq/symbols")
    }
}

struct PortfolioValuationTests {
    private let summary = PortfolioSummary(
        currency: "USD", latestMonth: "2026-12",
        totals: PortfolioTotals(investedAmount: 150, currentValue: 150, profit: 0),
        assets: [PortfolioAsset(assetType: "STOCKS", name: "Shares", investedAmount: 100, currentValue: 100, profit: 0),
                 PortfolioAsset(assetType: "GOLD", name: "Gold", investedAmount: 50, currentValue: 50, profit: 0)])

    private func row(_ type: String, quantity: Double?, price: Double?) -> HoldingRow {
        HoldingRow(holding: StockHolding(id: 1, currency: "USD", symbol: "A", name: "A", assetType: type, quantity: quantity, averageCost: 10),
                   quote: price.map { Quote(symbol: "A", price: $0) })
    }

    @Test func holdingsReplaceTheTypedAmountAndAddEtfs() {
        let result = PortfolioValuation(summary: summary, rows: [row("STOCK", quantity: 10, price: 20), row("ETF", quantity: 5, price: 10)], manualTypes: [])
        #expect(result.summary.totals?.currentValue == 300 && result.summary.totals?.investedAmount == 200)
        #expect(result.summary.assets.map(\.name) == ["ETFs", "Shares", "Gold"])
        #expect(result.summary.assets[1].currentValue == 200)
        #expect(result.summary.assets[1].allocationPercent == 66.67)
        #expect(result.notes.isEmpty)
    }

    @Test func theChosenTypedAmountStays() {
        let result = PortfolioValuation(summary: summary, rows: [row("STOCK", quantity: 10, price: 20)], manualTypes: ["STOCKS"])
        #expect(result.summary == summary && result.sources[.stocks]?.usesHoldings == false)
    }

    @Test func holdingsWithoutAValueAreNotUsed() {
        let result = PortfolioValuation(summary: summary, rows: [row("STOCK", quantity: nil, price: 20)], manualTypes: [])
        #expect(result.summary == summary && result.notes.count == 1)
    }
}

struct AmountInputTests {
    @Test func readsWhatTheWebAppReads() {
        func parse(_ text: String, _ separator: String = ".") -> Decimal? {
            AmountInput.parse(text, integerDigits: 4, fractionDigits: 2, decimalSeparator: separator)
        }
        #expect(parse("$1,234.50") == Decimal(string: "1234.5"))
        #expect(parse(".5") == Decimal(string: "0.5"))
        #expect(parse("12,5", ",") == Decimal(string: "12.5"))
        for bad in ["", ".", "-1", "1.234", "12345", "1e3", "1.2.3"] { #expect(parse(bad) == nil, "\(bad)") }
    }
}

@MainActor
struct EntryFormTests {
    private func form(_ transport: StubTransport) async -> EntryFormModel {
        let model = EntryFormModel(service: service(transport), market: .us, decimalSeparator: ".")
        await model.load()
        return model
    }

    @Test func savingKeepsEveryEntryAndReportsRetypedHoldings() async throws {
        let transport = StubTransport(json: monthJSON)
        let model = await form(transport)
        #expect(model.rows.map(\.code) == ["STOCKS", "GOLD", "COINS"])
        #expect(model.isSummed(model.rows[1]) && !model.hasChanges)

        model.rows[0].value = "1300.25"
        let outcome = await model.save()

        #expect(outcome == .saved(retyped: ["STOCKS"]))
        let sent = try JSONDecoder().decode(PortfolioMonthRequest.self, from: try #require(transport.requests.last?.httpBody))
        #expect(sent.entries.map(\.currentValue) == [Decimal(string: "1300.25")!, 310])
        #expect(sent.entries[0].investedAmount == Decimal(string: "1000.1"))
        #expect(sent.assetTypes.isEmpty && sent.subAssetTypes.isEmpty)
        #expect(transport.requests.last?.httpMethod == "PUT")
    }

    @Test func problemsStopTheSave() async {
        let transport = StubTransport(json: monthJSON)
        let model = await form(transport)
        model.rows[1].invested = "1"
        model.rows[1].value = "1"
        #expect(await model.save() == .notSaved)
        #expect(model.error?.contains("of its sub asset types") == true)
        model.rows[1].invested = ""
        model.rows[1].value = ""
        model.addAssetType()
        model.rows[3].invested = "5"
        #expect(await model.save() == .notSaved)
        #expect(model.error == "Every asset type needs a name.")
        model.rows[3].name = "gold"
        #expect(await model.save() == .notSaved)
        #expect(transport.requests.count == 1)
    }

    @Test func clearingASavedMonthAsksFirst() async {
        let model = await form(StubTransport(json: monthJSON))
        for index in model.rows.indices {
            model.rows[index].invested = ""
            model.rows[index].value = ""
        }
        #expect(await model.save() == .needsConfirmation)
        #expect(await model.save(confirmedClear: true) == .saved(retyped: []))
    }

    @Test func hidingKeepsSavedAmountsButClearsSuggestedOnes() async {
        let saved = await form(StubTransport(json: monthJSON))
        saved.toggleHidden("GOLD")
        #expect(saved.rows[1].isHidden && saved.rows[2].value == "310")

        let suggested = await form(StubTransport(json: monthJSON.replacingOccurrences(
            of: "\"saved\":true", with: "\"saved\":false,\"sourceMonth\":\"2026-11\"")))
        #expect(suggested.isSuggestion)
        suggested.toggleHidden("GOLD")
        #expect(suggested.rows[2].value == "")
        suggested.toggleHidden("GOLD")
        #expect(suggested.rows[2].value == "310")
    }

    @Test func renamingAddingSubAndDeletingAreSentAsTheWebAppSendsThem() async throws {
        let transport = StubTransport(json: monthJSON)
        let model = await form(transport)
        model.rows[model.rows.firstIndex { $0.code == "GOLD" }!].name = "Gold & silver"
        model.addSubAssetType(to: "GOLD")
        #expect(model.subRows(of: "GOLD").count == 2)
        model.delete("COINS")
        #expect(model.rows.first { $0.code == "COINS" }?.isHidden == true)
        let new = model.subRows(of: "GOLD").first { $0.isNew }!
        model.rows[model.rows.firstIndex { $0.code == new.code }!].name = "Bars"
        _ = await model.save(confirmedClear: true)
        let sent = try JSONDecoder().decode(PortfolioMonthRequest.self, from: try #require(transport.requests.last?.httpBody))
        #expect(sent.assetTypes.map(\.name) == ["Gold & silver"])
        #expect(Set(sent.subAssetTypes.map(\.name)) == ["Coins", "Bars"])
        #expect(sent.subAssetTypes.first { $0.name == "Coins" }?.hidden == true)
        #expect(!sent.entries.contains { $0.subAssetType == "COINS" })
    }

    @Test func aNewTypeThatIsDeletedJustGoesAway() async {
        let model = await form(StubTransport(json: monthJSON))
        model.addAssetType()
        let code = model.rows.last!.code
        model.delete(code)
        #expect(!model.rows.contains { $0.code == code })
    }

    @Test func aFailedLoadCannotBeSaved() async {
        let model = await form(StubTransport(json: "{}", status: 500))
        guard case .failed = model.state else { Issue.record("expected failure"); return }
        #expect(await model.save() == .notSaved)
    }
}

@MainActor
struct HoldingFormTests {
    private func form(_ transport: StubTransport, holding: StockHolding? = nil) -> HoldingFormModel {
        HoldingFormModel(service: service(transport), symbols: DemoSymbolSearchService(), sectors: DemoSectorsService(),
                         market: .us, holding: holding, decimalSeparator: ".")
    }

    @Test func addingNeedsASymbolAndValidNumbers() async throws {
        let transport = StubTransport([.init()])
        let model = form(transport)
        #expect(await model.save() == false)
        model.query = "cc"
        await model.search()
        model.choose(model.matches.first)
        model.quantity = "0"
        model.averageCost = "10"
        #expect(await model.save() == false)
        model.quantity = ""
        model.averageCost = "x"
        #expect(await model.save() == false)
        #expect(transport.requests.isEmpty)
        model.averageCost = "12.5"
        #expect(await model.save())
        #expect(try body(transport.requests.first).contains("\"symbol\":\"CCC\""))
    }

    @Test func editingStartsWithTheSavedValuesAndKeepsAnUnlistedSector() async {
        let holding = StockHolding(id: 3, currency: "USD", symbol: "A", name: "A", quantity: 2.5, averageCost: 10, sector: "Own")
        let transport = StubTransport(json: #"{"detail":"Already held."}"#, status: 409)
        let model = form(transport, holding: holding)
        await model.loadSectors()
        #expect(model.quantity == "2.5" && model.sectorChoices.first == "Own" && model.sectorChoices.count > 1)
        #expect(await model.save() == false)
        #expect(model.error == "Already held.")
    }
}

@MainActor
struct PortfolioActionTests {
    @Test func deletingAndChoosingTheTypedAmount() async {
        let model = PortfolioViewModel(service: DemoPortfolioService(), repollDelay: .zero)
        await model.load()
        await model.waitForPrices()
        #expect(model.valuation?.sources[.stocks]?.usesHoldings == true)
        await model.setManual(assetType: "STOCKS", manual: true)
        #expect(model.valuation?.sources[.stocks]?.usesHoldings == false)
        await model.deleteHolding(id: 1)
        #expect(model.actionError == nil)
    }

    @Test func aFailedDeleteIsReported() async {
        let transport = StubTransport(json: "{}", status: 500)
        let model = PortfolioViewModel(service: service(transport), repollDelay: .zero)
        await model.deleteHolding(id: 1)
        #expect(model.actionError?.hasPrefix("The holding could not be deleted.") == true)
    }
}

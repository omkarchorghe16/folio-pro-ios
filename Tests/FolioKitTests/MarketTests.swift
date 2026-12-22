import Foundation
import Testing
@testable import FolioKit

struct MarketTests {
    private let base = URL(string: "http://mac.local:8090")!

    @Test(arguments: [("us", WatchlistMarket.us, "/api/market/us", "Apple Inc."), ("india", .india, "/api/market/india", "Reliance Industries Ltd")])
    func decodesRealAnswersAndPostsTheSymbols(file: String, market: WatchlistMarket, path: String, name: String) async throws {
        let transport = StubTransport([.init(body: try Fixture.data("market-\(file)"))])
        let service = MarketDataService(client: APIClient(baseURL: base, transport: transport))
        let batch = try await service.quotes(market: market, symbols: ["X", "Y"])

        let quote = try #require(batch.quotes.first)
        #expect(quote.companyName == name)
        #expect(quote.price != nil && quote.change != nil && quote.changePercent != nil)
        #expect(quote.asOf != nil)
        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == path)
        #expect(String(decoding: request.httpBody ?? Data(), as: UTF8.self) == #"{"details":false,"symbols":["X","Y"]}"#
                || String(decoding: request.httpBody ?? Data(), as: UTF8.self) == #"{"symbols":["X","Y"],"details":false}"#)
    }

    @Test func noSymbolsMakeNoCall() async throws {
        let transport = StubTransport([])
        let batch = try await MarketDataService(client: APIClient(baseURL: base, transport: transport)).quotes(market: .us, symbols: [])
        #expect(batch.quotes.isEmpty)
        #expect(transport.requests.isEmpty)
    }

    @Test func aRowWithMissingFieldsStillDecodes() throws {
        let quote = try JSONDecoder().decode(Quote.self, from: Data(#"{"symbol":"ZZ"}"#.utf8))
        #expect(quote.price == nil && quote.direction == .flat)
    }

    @Test func directionFollowsTheChange() {
        #expect(Quote(symbol: "A", change: 1).direction == .up)
        #expect(Quote(symbol: "A", change: -1).direction == .down)
        #expect(Quote(symbol: "A", change: 0).direction == .flat)
    }

    @Test func formatting() {
        #expect(PriceFormat.price(338.65, currency: "USD") == "$338.65")
        #expect(PriceFormat.price(1288.6, currency: "INR") == "₹1,288.60")
        #expect(PriceFormat.price(nil, currency: "USD") == "—")
        #expect(PriceFormat.change(-2.78) == "-2.78")
        #expect(PriceFormat.change(3.9) == "+3.90")
        #expect(PriceFormat.change(0) == "0.00")
        #expect(PriceFormat.percent(-0.8142) == "-0.81%")
        #expect(PriceFormat.percent(nil) == "—")
    }
}

private final class ScriptedMarketData: MarketDataServicing, @unchecked Sendable {
    private let lock = NSLock()
    var batches: [Result<QuoteBatch, APIError>]
    private(set) var calls = 0

    init(_ batches: [Result<QuoteBatch, APIError>]) { self.batches = batches }

    private(set) var detailsAsked: [Bool] = []

    func quotes(market: WatchlistMarket, symbols: [String], details: Bool) async throws -> QuoteBatch {
        try lock.withLock {
            calls += 1
            detailsAsked.append(details)
            return try (batches.count > 1 ? batches.removeFirst() : batches[0]).get()
        }
    }
}

@MainActor
struct WatchlistPricesTests {
    private func model(_ market: ScriptedMarketData) async -> WatchlistsViewModel {
        let model = WatchlistsViewModel(service: DemoWatchlistsService(), marketData: market, repollDelay: .zero)
        await model.load()
        await model.waitForPrices()
        return model
    }

    @Test func loadsPricesForTheShownList() async {
        let data = ScriptedMarketData([.success(QuoteBatch(quotes: [Quote(symbol: "msft", price: 400)], refreshing: []))])
        let model = await model(data)
        #expect(model.quote(for: WatchlistItem(id: 1, symbol: "MSFT", name: "m"))?.price == 400)
        #expect(!model.isUpdatingPrices)
        #expect(data.calls == 1)
    }

    @Test func asksAgainWhileSymbolsAreRefreshingButNotForever() async {
        let refreshing = QuoteBatch(quotes: [Quote(symbol: "MSFT", price: 1)], refreshing: ["MSFT"])
        let data = ScriptedMarketData([.success(refreshing)])
        let model = await model(data)
        #expect(data.calls == 4) // the first call and three more
        #expect(!model.isUpdatingPrices)
    }

    @Test func aPriceFailureKeepsTheStocksAndExplains() async {
        let model = await model(ScriptedMarketData([.failure(.network("offline"))]))
        #expect(model.selected != nil)
        #expect(model.priceError?.hasPrefix("Prices could not be loaded.") == true)
        #expect(!model.isUpdatingPrices)
    }

    @Test func choosingAnotherListLoadsItsPrices() async {
        let data = ScriptedMarketData([.success(QuoteBatch(quotes: [], refreshing: []))])
        let model = await model(data)
        model.select(list: model.lists[1])
        await model.waitForPrices()
        #expect(data.calls == 2)
    }
}

@MainActor
struct WatchlistColumnValuesTests {
    private struct Columns: ColumnPreferencesServicing {
        let keys: [String]
        func columns() async throws -> [String] { keys }
        func save(_ keys: [String]) async throws -> [String] { keys }
    }

    @Test func aRowShowsTheFirstThreeChosenColumnsItDoesNotShowAlready() async {
        let data = ScriptedMarketData([.success(QuoteBatch(quotes: [
            Quote(symbol: "MSFT", price: 400, extras: ["marketCap": .number(3.1e12), "roe": .number(35.456), "sector": .text("Technology"), "peRatio": .number(31.2)]),
        ], refreshing: []))])
        let keys = ["symbol", "price", "marketCap", "roe", "sector", "peRatio"]
        let model = WatchlistsViewModel(service: DemoWatchlistsService(), marketData: data, repollDelay: .zero, columns: Columns(keys: keys))
        await model.load()
        await model.waitForPrices()
        #expect(model.extraColumns.map(\.key) == ["marketCap", "roe", "sector"])
        #expect(data.detailsAsked.allSatisfy { $0 }, "the details are asked for from the first call, once the columns are known")
        let item = WatchlistItem(id: 1, symbol: "MSFT", name: "Microsoft", isFavorite: false)
        let shown = model.extras(for: item)
        #expect(shown.map(\.label) == ["Market Cap", "Return on equity", "Sector / industry"])
        #expect(shown.map(\.value) == ["$3.10T", "35.46%", "Technology"])
    }

    @Test func withoutExtraColumnsTheDetailsAreNotAskedFor() async {
        let data = ScriptedMarketData([.success(QuoteBatch(quotes: [Quote(symbol: "MSFT", price: 400)], refreshing: []))])
        let model = WatchlistsViewModel(service: DemoWatchlistsService(), marketData: data, repollDelay: .zero,
                                        columns: Columns(keys: WatchlistColumn.defaultKeys))
        await model.load()
        await model.waitForPrices()
        #expect(model.extraColumns.isEmpty && data.detailsAsked.allSatisfy { !$0 })
        #expect(WatchlistColumn.all.first { $0.key == "peRatio" }?.text(nil, market: .us) == "—")
    }

    @Test func aRowOfTheMarketFeedKeepsItsOtherValues() throws {
        let json = #"{"symbol":"AAA","price":{"value":10.5},"peRatio":{"value":21.5},"company":{"value":{"sector":"Tech"}}}"#
        let quote = try JSONDecoder().decode(Quote.self, from: Data(json.utf8))
        #expect(quote.price == 10.5 && quote.extras["peRatio"] == .number(21.5) && quote.extras["sector"] == .text("Tech"))
    }
}

@MainActor
struct WatchlistTableTests {
    private let items = [
        WatchlistItem(id: 1, symbol: "AAA", name: "Alpha", isFavorite: false),
        WatchlistItem(id: 2, symbol: "BBB", name: "Beta", isFavorite: true),
        WatchlistItem(id: 3, symbol: "CCC", name: "Gamma", isFavorite: false),
        WatchlistItem(id: 4, symbol: "DDD", name: "Delta", isFavorite: false),
    ]
    private var quotes: [String: Quote] {
        [
            "AAA": Quote(symbol: "AAA", price: 30, changePercent: 1.5, extras: ["peRatio": .number(12), "sector": .text("Tech")]),
            "BBB": Quote(symbol: "BBB", price: 10, changePercent: -2, extras: ["peRatio": .number(40), "sector": .text("Energy")]),
            "CCC": Quote(symbol: "CCC", price: 20, changePercent: 0.5, extras: ["peRatio": .number(5)]),
        ]
    }
    private func column(_ key: String) -> WatchlistColumn { WatchlistColumn.all.first { $0.key == key }! }
    private func order(_ key: String?, ascending: Bool) -> [String] {
        WatchlistTable.sorted(items, by: key.map(column), ascending: ascending) { quotes[$0.symbol] }.map(\.symbol)
    }

    @Test func usesTheChosenColumnsThatHaveACell() {
        let columns = WatchlistTable.columns(for: ["symbol", "trend", "price", "nope", "peRatio", "description"])
        #expect(columns.map(\.key) == ["symbol", "price", "peRatio"])
    }

    @Test func sortsByNumbersAndTextWithEmptyCellsLast() {
        #expect(order(nil, ascending: true) == ["BBB", "AAA", "CCC", "DDD"], "favorites first, then by symbol")
        #expect(order("price", ascending: true) == ["BBB", "CCC", "AAA", "DDD"])
        #expect(order("price", ascending: false) == ["AAA", "CCC", "BBB", "DDD"])
        #expect(order("peRatio", ascending: false) == ["BBB", "AAA", "CCC", "DDD"])
        #expect(order("sector", ascending: true) == ["BBB", "AAA", "CCC", "DDD"], "text sorts as text; CCC and DDD have none")
        #expect(order("change", ascending: true) == ["BBB", "CCC", "AAA", "DDD"])
    }

    @Test func writesTheCells() {
        let quote = quotes["AAA"]
        let item = items[0]
        #expect(WatchlistTable.cell(item, column("symbol"), quote: quote, currency: "USD", market: .us) == "AAA")
        #expect(WatchlistTable.cell(item, column("peRatio"), quote: quote, currency: "USD", market: .us) == "12")
        #expect(WatchlistTable.cell(item, column("sector"), quote: quote, currency: "USD", market: .us) == "Tech")
        #expect(WatchlistTable.cell(item, column("peRatio"), quote: nil, currency: "USD", market: .us) == "—")
        #expect(WatchlistTable.cell(item, column("name"), quote: nil, currency: "USD", market: .us) == "Alpha")
    }

    @Test func aHeaderTapSortsTurnsRoundAndThenClears() async {
        struct Columns: ColumnPreferencesServicing {
            func columns() async throws -> [String] { ["symbol", "price", "peRatio"] }
            func save(_ keys: [String]) async throws -> [String] { keys }
        }
        let data = ScriptedMarketData([.success(QuoteBatch(quotes: [Quote(symbol: "MSFT", price: 400, extras: ["peRatio": .number(30)])], refreshing: []))])
        let model = WatchlistsViewModel(service: DemoWatchlistsService(), marketData: data, repollDelay: .zero, columns: Columns())
        await model.load()
        await model.waitForPrices()
        #expect(model.tableColumns.map(\.key) == ["symbol", "price", "peRatio"])
        #expect(data.detailsAsked.allSatisfy { $0 }, "a chosen ratio column asks for the details")
        let pe = model.tableColumns[2]
        model.toggleSort(pe)
        #expect(model.sortKey == "peRatio" && model.sortAscending)
        model.toggleSort(pe)
        #expect(model.sortKey == "peRatio" && !model.sortAscending)
        model.toggleSort(pe)
        #expect(model.sortKey == nil)
    }
}

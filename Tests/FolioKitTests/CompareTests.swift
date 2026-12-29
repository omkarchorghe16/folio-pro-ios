import Foundation
import Testing
@testable import FolioKit

private actor StubData: StockDataServicing {
    private var answers: [String: [Result<(StockMarketData?, Bool), APIError>]]
    init(_ answers: [String: [Result<(StockMarketData?, Bool), APIError>]]) { self.answers = answers }

    func data(market: WatchlistMarket, symbol: String) async throws -> (data: StockMarketData?, isRefreshing: Bool) {
        var left = answers[symbol] ?? []
        let answer = left.count > 1 ? left.removeFirst() : left[0]
        answers[symbol] = left
        let (data, refreshing) = try answer.get()
        return (data, refreshing)
    }
}

private let pair = StockPair(first: StockRef(market: .us, symbol: "AAA", name: "Alpha"), second: StockRef(market: .us, symbol: "BBB", name: "Beta"))

@MainActor
struct CompareTests {
    private func model(_ answers: [String: [Result<(StockMarketData?, Bool), APIError>]]) -> CompareViewModel {
        CompareViewModel(pair: pair, service: StubData(answers), repollDelay: .zero)
    }

    @Test func bothStocksStandSideBySideAndAGapIsADash() async {
        let alpha = StockMarketData(values: ["price": .number(10), "peRatio": .number(20), "beta": .number(1.1)])
        let beta = StockMarketData(values: ["price": .number(12.5), "peRatio": .number(15), "sector": .text("Energy")])
        let model = model(["AAA": [.success((alpha, false))], "BBB": [.success((nil, true)), .success((beta, false))]])
        await model.load()
        #expect(model.state == .loaded && model.message == nil && !model.isRefreshing, "asked again until both had arrived")
        #expect(model.groups.map(\.title) == ["At a glance", "Valuation", "Risk and trend"])
        #expect(model.groups[0].rows == [ComparisonRow(label: "Price", first: "$10.00", second: "$12.50"),
                                         ComparisonRow(label: "Sector", first: "—", second: "Energy")])
        #expect(model.groups[1].rows == [ComparisonRow(label: "P/E", first: "20", second: "15")])
        #expect(model.groups[2].rows.map(\.second) == ["—"])
    }

    @Test func oneFailureNamesTheStockAndTwoFail() async {
        let alpha = StockMarketData(values: ["price": .number(10)])
        let one = model(["AAA": [.success((alpha, false))], "BBB": [.failure(.invalidURL("x"))]])
        await one.load()
        #expect(one.state == .loaded && one.message?.contains("BBB") == true && one.groups.count == 1)
        let none = model(["AAA": [.failure(.invalidURL("x"))], "BBB": [.failure(.invalidURL("x"))]])
        await none.load()
        guard case .failed = none.state else { Issue.record("expected a failure"); return }
        #expect(none.groups.isEmpty)
    }

    @Test func namedFiltersAreSavedReplacedChosenAndDeleted() async {
        let store = InMemoryScreenerFilterStore()
        let model = ScreenerViewModel(service: DemoScreenerService(), store: store)
        await model.load()
        #expect(!model.savePreset(named: "Empty"), "nothing is chosen")
        await model.setChoice("Under 15", for: .peRatio)
        #expect(!model.savePreset(named: "  ") && model.savePreset(named: " Cheap "))
        await model.setMarket(.india)
        await model.setSector(model.sectors.first?.name ?? "")
        #expect(model.savePreset(named: "Big in India") && model.presets.map(\.name) == ["Big in India", "Cheap"])
        await model.apply(model.presets[1])
        #expect(model.filters.market == .us && model.filters.peRatio == "Under 15" && model.shown != nil && model.industries.isEmpty)
        await model.apply(model.presets[0])
        #expect(model.filters.market == .india && !model.industries.isEmpty)
        #expect(model.savePreset(named: "CHEAP") && model.presets.count == 2, "the same name replaces")
        #expect(ScreenerViewModel(service: DemoScreenerService(), store: store).presets == model.presets, "there at the next start")
        model.deletePreset(model.presets[0])
        #expect(model.presets.map(\.name) == ["CHEAP"] && store.loadPresets() == model.presets)
    }
}

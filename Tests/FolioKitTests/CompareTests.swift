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

private actor StubAnalyses: AnalysisServicing {
    private let contents: [String: String]
    private(set) var asked: [String] = []
    init(_ contents: [String: String] = [:]) { self.contents = contents }

    private func state(_ subject: AnalysisSubject, _ json: String?) throws -> AnalysisState {
        guard let json else { return AnalysisState() }
        let content = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
        return AnalysisState(analyses: [SavedAnalysis(provider: "GEMINI", model: nil, generatedAt: .now, content: content)])
    }
    func saved(_ subject: AnalysisSubject) async throws -> AnalysisState { try state(subject, contents[subject.title]) }
    func generate(_ subject: AnalysisSubject) async throws -> AnalysisState {
        asked.append(subject.title)
        return try state(subject, #"{"summary":"New."}"#)
    }
}

private func fact(_ label: String, _ value: String) -> CompareFact { .named(label, value) }

@MainActor
struct CompareTests {
    private func model(_ answers: [String: [Result<(StockMarketData?, Bool), APIError>]], analyses: StubAnalyses = StubAnalyses()) -> CompareViewModel {
        let services = CompareServices(symbols: DemoSymbolSearchService(), stocks: StubData(answers), funds: DemoMutualFundService(),
                                       coins: DemoCryptoCatalogService(), analyses: analyses)
        return CompareViewModel(pair: pair, services: services, repollDelay: .zero)
    }

    private func load(_ model: CompareViewModel) async {
        await model.first?.load()
        await model.second?.load()
    }

    @Test func bothStocksStandSideBySideAndAGapIsADash() async {
        let alpha = StockMarketData(values: ["price": .number(10), "peRatio": .number(20), "beta": .number(1.1), "roe": .number(12), "debtToEquity": .number(-1)])
        let beta = StockMarketData(values: ["price": .number(12.5), "peRatio": .number(15), "sector": .text("Energy"), "roe": .number(18), "debtToEquity": .number(2)])
        let model = model(["AAA": [.success((alpha, false))], "BBB": [.success((nil, true)), .success((beta, false))]])
        await load(model)
        #expect(model.second?.price == "$12.50" && model.second?.message == nil, "asked again until it had arrived")
        #expect(model.figures.map(\.title) == ["At a glance", "Valuation", "Quality and growth", "Risk and trend"])
        #expect(model.figures[0].rows == [ComparisonRow(label: "Price", first: "$10.00", second: "$12.50"),
                                          ComparisonRow(label: "Sector", first: "—", second: "Energy")])
        #expect(model.figures[1].rows == [ComparisonRow(label: "P/E", first: "20", second: "15")], "a P/E is not better or worse")
        #expect(model.figures[2].rows.map(\.better) == [.second, nil], "a negative debt ratio is not little debt")
        #expect(model.figures[3].rows.map(\.second) == ["—"])
    }

    @Test func aFailureIsNamedOnItsOwnSide() async {
        let alpha = StockMarketData(values: ["price": .number(10)])
        let model = model(["AAA": [.success((alpha, false))], "BBB": [.failure(.invalidURL("x"))]])
        await load(model)
        #expect(model.first?.message == nil && model.second?.message != nil && model.figures.count == 1)
    }

    @Test func anotherKindOrMarketEmptiesBothSides() async {
        let model = model([:])
        model.setKind(.stocks)
        #expect(model.isComplete)
        model.setMarket(.india)
        #expect(model.first == nil && model.second == nil)
        model.choose(.stock(pair.first), for: .first)
        model.setKind(.funds)
        #expect(!model.isComplete && model.first == nil && model.figures.isEmpty && model.topics.isEmpty)
    }

    @Test func onlyLikeIsComparedWithLike() {
        let model = model([:])
        let indian = StockRef(market: .india, symbol: "CCC", name: "Gamma")
        for other in [CompareItem.stock(indian), .etf(pair.first), .fund(FundRow(schemeCode: "D1", name: "Fund")), .coin(CryptoCoin(id: 1, symbol: "BTC"))] {
            model.choose(other, for: .second)
            #expect(model.second?.item == .stock(pair.second), "\(other.title) is refused")
        }
        let mixed = CompareViewModel(pair: StockPair(first: pair.first, second: indian), services: model.services)
        #expect(mixed.first != nil && mixed.second == nil)
        #expect(CompareKind.funds.allowed(in: .us) == "India mutual funds" && CompareKind.etfs.allowed(in: .us) == "US ETFs")
    }

    @Test func theSearchOffersOneKindAndNotTheOtherSide() async {
        let model = model([:])
        model.setKind(.crypto)
        let coins = model.makeSearch(for: .first)
        await coins.search()
        #expect(coins.matches.count > 1, "the person's coins show before anything is typed")
        model.choose(coins.matches[0], for: .first)
        let others = model.makeSearch(for: .second)
        await others.search()
        #expect(others.matches == Array(coins.matches.dropFirst()))
        others.query = "zzz"
        await others.search()
        #expect(others.matches.isEmpty && others.note?.contains("zzz") == true)

        model.setKind(.funds)
        let funds = model.makeSearch(for: .first)
        await funds.search()
        #expect(funds.matches.isEmpty && funds.note == nil)
        funds.query = "demo"
        await funds.search()
        for (item, side) in zip(funds.matches, CompareSide.allCases) { model.choose(item, for: side) }
        await load(model)
        #expect(model.figures.map(\.title) == ["Returns", "Facts", "Top holdings", "Sectors"] && model.first?.price == "₹42.50")
        #expect(model.figures[2].rows.map(\.label) == ["Gamma Ltd", "Alpha Corp", "Delta Ltd"], "without its place in the list")

        model.setKind(.etfs)
        let etfs = model.makeSearch(for: .first)
        etfs.query = "bbb"
        await etfs.search()
        #expect(etfs.matches.map(\.title) == ["BBB"] && etfs.matches.first?.stock != nil)
    }

    @Test func analysesAreLinedUpByTopicWhateverTheAICallsAFigure() async throws {
        let alpha = """
        {"summary":"Alpha text.","verdict":{"attractiveness":"HIGH","riskLevel":"LOW","reasoning":"Why."},
         "keyFacts":[{"label":"Market Cap","value":"$10 billion","note":"Large"},{"label":"Founded","value":"1990"}],
         "fundamentals":{"groups":[{"name":"Profit","rating":"STRONG","metrics":[{"label":"ROE","value":"20%","note":"Best in years"}]}]},
         "performance":{"returns":[{"period":"1Y","percent":12},{"period":"3Y","percent":40}]},
         "risks":[{"title":"One supplier","level":"HIGH","detail":"Text."}],
         "sections":[{"title":"Business risks","text":"Free text."}]}
        """
        let beta = """
        {"summary":"Beta text.","verdict":{"attractiveness":"HIGH","riskLevel":"HIGH"},
         "keyFacts":[{"label":"Market Value","value":"$8 billion"}],
         "fundamentals":{"groups":[{"name":"Profit","rating":"WEAK","metrics":[{"label":"Return on Equity (ROE)","value":"8%"}]}]},
         "performance":{"returns":[{"period":"1 Year","percent":30},{"period":"3 years","percent":9}]},
         "sections":[{"title":"What can go wrong","text":"Other text."}]}
        """
        let none: [Result<(StockMarketData?, Bool), APIError>] = [.success((nil, false))]
        let model = model(["AAA": none, "BBB": none], analyses: StubAnalyses(["Alpha": alpha, "Beta": beta]))
        await load(model)
        let topics = model.topics
        #expect(topics.map(\.title) == ["Summary", "Verdict", "Key facts", "Fundamentals", "Share price", "Risks", "More on the risks"])
        #expect(topics[1].rows.map(\.better) == [nil, .first] && topics[1].first.count == 1 && topics[1].second.isEmpty)
        #expect(topics[2].rows.map(\.label) == ["Market Cap", "Founded"], "what both have comes first")
        #expect(topics[2].rows[0].firstNote == "Large" && topics[2].rows[1].second == "—")
        #expect(topics[3].rows.map(\.better) == [.first, .first] && topics[3].rows[1].firstNote == "Best in years" && !topics[3].hasTexts)
        #expect(topics[4].rows.map(\.label) == ["Return, 1 year", "Return, 3 years"])
        #expect(topics[4].rows.map(\.better) == [.second, nil], "a total and a yearly figure cannot be told apart")
        #expect(topics[6].first.first?.title == "Business risks" && topics[6].second.first?.title == "What can go wrong")
    }

    @Test func onlyTheAskedSideIsWritten() async {
        let analyses = StubAnalyses()
        let model = model([:], analyses: analyses)
        #expect(model.topics.isEmpty)
        await model.second?.analysis.generate()
        #expect(await analyses.asked == ["Beta"] && model.first?.analysis.shown == nil && model.topics.map(\.title) == ["Summary"])
    }

    @Test func labelsOfTheSameFigureShareAKey() {
        for names in [["Market Cap", "Market Value", "Market Capitalization"], ["P/E Ratio", "Trailing P/E", "Price to Earnings Ratio"],
                      ["3Y Revenue CAGR", "Revenue Growth 3Y CAGR", "Revenue Growth (3 Years)"], ["Largest Fall", "Max Drawdown"],
                      ["EV/EBITDA", "EV / EBITDA", "EV to EBITDA"], ["Net Margin", "Net Profit Margin"]] {
            #expect(Set(names.map(CompareLabels.key)).count == 1, "\(names)")
        }
        for (one, other) in [("Forward P/E", "Trailing P/E"), ("Max Drawdown (3Y)", "Max Drawdown (5Y)"), ("Revenue CAGR", "Revenue Growth"), ("Revenue", "Revenue Growth")] {
            #expect(CompareLabels.key(one) != CompareLabels.key(other))
        }
        #expect(["1Y", "1-Year", "1 Year"].map(CompareLabels.period) == ["1 year", "1 year", "1 year"])
        #expect(CompareLabels.period("3Y (Ann.)") == "3 years a year" && CompareLabels.period("3Y Volatility") == nil)
        #expect(CompareLabels.number("₹1,150 Cr") == nil && CompareLabels.number("10-12%") == nil && CompareLabels.number("-3.5%")?.value == -3.5)
    }

    @Test func theBetterSideIsMarkedOnlyWhereItIsClear() {
        func better(_ label: String, _ first: String, _ second: String) -> CompareSide? { CompareFact.betterSide(fact(label, first), fact(label, second)) }
        #expect(better("Expense Ratio", "0.09%", "0.19%") == .first && better("ROE", "12%", "19.5%") == .second)
        #expect(better("Largest Fall", "18%", "-28.5%") == .first)
        #expect(better("P/E Ratio", "12", "40") == nil && better("ROE", "15%", "15%") == nil && better("Debt to Equity", "35%", "0.35") == nil)
        let years = CompareFact.rows([fact("Revenue (FY25)", "10"), fact("Revenue (FY24)", "8")], [fact("Revenue (FY23)", "7")])
        #expect(years.map(\.first) == ["10", "8"] && years[0].secondNote == "Revenue (FY23)")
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

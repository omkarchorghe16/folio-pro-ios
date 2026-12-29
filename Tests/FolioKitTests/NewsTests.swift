import Foundation
import Testing
@testable import FolioKit

private struct StubAnalyses: AnalysisServicing {
    /// The answer of a symbol; nil fails, an empty text is a stock without an analysis.
    let content: @Sendable (String) -> String?

    func saved(_ subject: AnalysisSubject) async throws -> AnalysisState {
        guard case let .stock(stock) = subject, let text = content(stock.symbol) else { throw APIError.invalidURL("x") }
        guard !text.isEmpty else { return AnalysisState() }
        return AnalysisState(analyses: [SavedAnalysis(provider: "GEMINI", model: nil, generatedAt: Date(),
                                                      content: try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)))])
    }

    func generate(_ subject: AnalysisSubject) async throws -> AnalysisState {
        Issue.record("the news must never ask an AI")
        return AnalysisState()
    }
}

private struct StubLists: WatchlistsServicing {
    let lists: [Watchlist]
    func watchlists(market: WatchlistMarket) async throws -> [Watchlist] { lists.filter { $0.market == market } }
    func add(symbol: String, name: String, to list: Watchlist) async throws -> [WatchlistItem] { [] }
    func remove(symbol: String, from list: Watchlist) async throws {}
    func setStockFavorite(market: WatchlistMarket, symbol: String, isFavorite: Bool) async throws {}
    func setListFavorite(id: Int, isFavorite: Bool) async throws {}
    func saveListOrder(market: WatchlistMarket, ids: [Int]) async throws {}
}

private func list(_ symbols: [String], id: Int = 1, isFavorite: Bool = true) -> Watchlist {
    Watchlist(id: id, name: "L\(id)", market: .us, currency: "USD", isFavorite: isFavorite,
              items: symbols.enumerated().map { WatchlistItem(id: $0, symbol: $1, name: $1) })
}

@MainActor
struct NewsTests {
    /// 28 December 2026, noon, wherever the test runs.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12))!

    private func model(_ lists: [Watchlist], _ content: @escaping @Sendable (String) -> String?) -> NewsViewModel {
        NewsViewModel(watchlists: StubLists(lists: lists), analyses: StubAnalyses(content: content), now: { [now] in now })
    }

    @Test func theNewsOfTheFavoriteListsIsGroupedByDayAndSharedHeadlinesAreOne() async {
        let model = model([list(["AAA", "BBB", "CCC", "DDD"]), list(["AAA"], id: 2), list(["ZZZ"], id: 3, isFavorite: false)]) { symbol in
            switch symbol {
            case "AAA": #"{"news":[{"headline":"Both","publisher":"Paper","date":"2026-12-28"},{"headline":"Old","date":"2026-12-01"},{"headline":"Undated"}]}"#
            case "BBB": #"{"news":[{"headline":"Both","publisher":"Paper","date":"2026-12-28"},{"headline":"Late","date":"2026-12-27T22:00:00Z"}]}"#
            case "CCC": ""
            case "DDD": nil
            default: #"{"news":[{"headline":"Not a favorite list"}]}"#
            }
        }
        await model.load()
        #expect(model.state == .loaded && model.hasFavoriteList)
        #expect(model.days.map(\.id) == ["2026-12-28", "2026-12-27", "2026-12-01", ""])
        #expect(model.days.first?.title == "Today" && model.days[1].title == "Yesterday" && model.days.last?.title == "No date")
        #expect(model.days[2].title.contains("2026"))
        #expect(model.days[0].items.map(\.detail) == ["AAA, BBB · Paper"])
        #expect(model.withoutAnalysis.map(\.symbol) == ["CCC"] && model.failedCount == 1)
    }

    @Test func aMarketWithoutAFavoriteListSaysSo() async {
        let model = model([list(["AAA"], isFavorite: false)]) { _ in "" }
        await model.load()
        #expect(model.state == .loaded && !model.hasFavoriteList && model.days.isEmpty)
    }

    @Test func whenNothingCanBeReadItFailsAndAnotherMarketStartsAnew() async {
        let model = model([list((1...20).map { "S\($0)" })]) { _ in nil }
        await model.load()
        guard case .failed = model.state else { Issue.record("expected a failure"); return }
        await model.select(market: .india)
        #expect(model.state == .loaded && !model.hasFavoriteList && model.failedCount == 0)
    }

    @Test func demoDataHasNewsOfToday() async {
        let model = NewsViewModel(watchlists: DemoWatchlistsService(), analyses: DemoAnalysisService())
        await model.load()
        #expect(model.days.first?.title == "Today" && model.days.first?.items.first?.stocks.map(\.symbol) == ["MSFT"])
    }
}

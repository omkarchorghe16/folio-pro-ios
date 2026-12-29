import Foundation
import Observation

/// The news of the stocks in the favorite watchlists of one market. It comes from the saved AI analyses, which hold the headlines the
/// server found when each was written: nothing is asked of an AI or a news provider here.
@MainActor @Observable
public final class NewsViewModel {
    public enum State: Equatable, Sendable {
        case loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .loading
    public private(set) var market: WatchlistMarket
    public private(set) var days: [NewsDay] = []
    /// False when no watchlist of the market is starred.
    public private(set) var hasFavoriteList = true
    /// Stocks without a saved analysis, so without news.
    public private(set) var withoutAnalysis: [StockRef] = []
    /// How many analyses could not be read.
    public private(set) var failedCount = 0

    private let watchlists: any WatchlistsServicing
    private let analyses: any AnalysisServicing
    private let now: @Sendable () -> Date
    /// How many analyses are read at the same time.
    private static let parallelReads = 6

    public init(watchlists: any WatchlistsServicing, analyses: any AnalysisServicing, market: WatchlistMarket = .us,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.watchlists = watchlists
        self.analyses = analyses
        self.market = market
        self.now = now
    }

    public func select(market newMarket: WatchlistMarket) async {
        guard newMarket != market else { return }
        market = newMarket
        days = []
        withoutAnalysis = []
        failedCount = 0
        state = .loading
        await load()
    }

    public func load() async {
        let asked = market
        do {
            let favorites = try await watchlists.watchlists(market: asked).filter(\.isFavorite)
            var seen: Set<String> = []
            let stocks = favorites.flatMap(\.sortedItems).compactMap { item -> StockRef? in
                let symbol = WatchlistSymbol.normalized(item.symbol, market: asked)
                return seen.insert(symbol).inserted ? StockRef(market: asked, symbol: symbol, name: item.name) : nil
            }
            let answers = await read(stocks)
            guard !Task.isCancelled, asked == market else { return }
            if let error = answers.first?.error, answers.allSatisfy({ $0.found == nil }) { throw error }
            hasFavoriteList = !favorites.isEmpty
            failedCount = answers.count { $0.found == nil }
            withoutAnalysis = answers.filter { $0.found?.hasAnalysis == false }.map(\.stock)
            days = NewsDay.days(Self.merged(answers.flatMap { $0.found?.items ?? [] }), now: now())
            state = .loaded
        } catch {
            guard !Task.isCancelled, asked == market, days.isEmpty else { return }
            state = .failed((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }

    private struct Answer: Sendable {
        let stock: StockRef
        /// Nil when the read failed.
        var found: (items: [NewsItem], hasAnalysis: Bool)?
        var error: (any Error)?
    }

    /// Reads the saved analyses, a few at a time, and gives them back in the order of the stocks.
    private func read(_ stocks: [StockRef]) async -> [Answer] {
        let analyses = analyses
        return await withTaskGroup(of: (Int, Answer).self) { group in
            var waiting = Array(stocks.enumerated()).makeIterator()
            func readNext() {
                guard let (index, stock) = waiting.next() else { return }
                group.addTask {
                    do {
                        let saved = AIAnswers.latest(try await analyses.saved(.stock(stock)).analyses, generatedAt: \.generatedAt)
                        return (index, Answer(stock: stock, found: (saved?.news(for: stock) ?? [], saved != nil)))
                    } catch {
                        return (index, Answer(stock: stock, error: error))
                    }
                }
            }
            for _ in 0..<Self.parallelReads { readNext() }
            var answers: [(Int, Answer)] = []
            while let answer = await group.next() {
                answers.append(answer)
                readNext()
            }
            return answers.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// The same headline found for several stocks is one item that names them all.
    private static func merged(_ items: [NewsItem]) -> [NewsItem] {
        var result: [NewsItem] = []
        var places: [String: Int] = [:]
        for item in items {
            if let place = places[item.headline] {
                for stock in item.stocks where !result[place].stocks.contains(stock) { result[place].stocks.append(stock) }
            } else {
                places[item.headline] = result.count
                result.append(item)
            }
        }
        return result
    }
}

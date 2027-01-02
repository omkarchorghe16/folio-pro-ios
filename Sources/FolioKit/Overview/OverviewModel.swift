import Foundation
import Observation

/// The saved analyses and prices of a page's overview. Each part can fail without the other.
@MainActor @Observable
public final class OverviewModel {
    public static let shown = 6

    public private(set) var latest: [LatestAnalysis] = []
    public private(set) var isLoading = false
    public private(set) var latestProblem: String?
    public private(set) var prices: [String: SavedPrice] = [:]
    public private(set) var movers = PriceMovers([])
    public private(set) var pricesProblem: String?

    private var market: WatchlistMarket?
    private var request = 0
    private let area: AnalysisArea
    private let service: any OverviewServicing

    public init(area: AnalysisArea, service: any OverviewServicing) {
        self.area = area
        self.service = service
    }

    /// Loads both parts; `symbols` are the tickers to price. What an older load brings after a newer one started is dropped.
    public func load(market newMarket: WatchlistMarket, symbols: [String] = []) async {
        request += 1
        let mine = request
        if newMarket != market {
            latest = []
            prices = [:]
            movers = PriceMovers([])
        }
        market = newMarket
        isLoading = true
        latestProblem = nil
        pricesProblem = nil
        async let analyses = answer { try await self.service.latestAnalyses(area: self.area, market: newMarket) }
        async let saved = answer { symbols.isEmpty ? [] : try await self.service.savedPrices(market: newMarket, symbols: symbols) }
        let (newAnalyses, newPrices) = await (analyses, saved)
        guard mine == request else { return }
        isLoading = false
        guard !Task.isCancelled else { return }
        switch newAnalyses {
        case let .success(list): latest = list
        case let .failure(error): latestProblem = "The latest analyses could not be loaded. " + Self.message(error)
        }
        switch newPrices {
        case let .success(list):
            prices = Dictionary(list.map { ($0.symbol, $0) }, uniquingKeysWith: { first, _ in first })
            movers = PriceMovers(list)
        case let .failure(error): pricesProblem = "The saved prices could not be loaded. " + Self.message(error)
        }
    }

    /// The newest analyses the page can open, at most six.
    public func rows(_ open: (LatestAnalysis) -> OverviewAnalysis?) -> [OverviewAnalysis] { Array(latest.compactMap(open).prefix(Self.shown)) }

    private func answer<Value: Sendable>(_ ask: @Sendable () async throws -> Value) async -> Result<Value, any Error> {
        do { return .success(try await ask()) } catch { return .failure(error) }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

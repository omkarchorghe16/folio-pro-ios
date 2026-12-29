import Foundation
import Observation

public struct ComparisonRow: Equatable, Identifiable, Sendable {
    public let label: String
    public let first: String
    public let second: String
    public var id: String { label }
}

public struct ComparisonGroup: Equatable, Identifiable, Sendable {
    public let title: String
    public let rows: [ComparisonRow]
    public var id: String { title }
}

/// Two stocks of the same market to look at side by side.
public struct StockPair: Hashable, Sendable {
    public let first: StockRef
    public let second: StockRef

    public init(first: StockRef, second: StockRef) {
        self.first = first
        self.second = second
    }
}

/// The figures of two stocks side by side, asked again while the backend refreshes them.
@MainActor @Observable
public final class CompareViewModel {
    public enum State: Equatable, Sendable {
        case loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .loading
    public private(set) var isRefreshing = false
    /// Names the stock whose figures could not be loaded, while the other one shows.
    public private(set) var message: String?
    public let pair: StockPair

    private var data: [StockRef: StockMarketData] = [:]
    private let service: any StockDataServicing
    private let repollDelay: Duration

    public init(pair: StockPair, service: any StockDataServicing, repollDelay: Duration = .seconds(3)) {
        self.pair = pair
        self.service = service
        self.repollDelay = repollDelay
    }

    /// Price and place first, then the groups of the stock page.
    public var groups: [ComparisonGroup] {
        let (first, second) = (data[pair.first], data[pair.second])
        let currency = pair.first.market == .us ? "USD" : "INR"
        func row(_ label: String, _ text: (StockMarketData) -> String?) -> ComparisonRow? {
            let values = [first, second].map { $0.flatMap(text) }
            guard values.contains(where: { $0 != nil }) else { return nil }
            return ComparisonRow(label: label, first: values[0] ?? PriceFormat.missing, second: values[1] ?? PriceFormat.missing)
        }
        let top = [
            row("Price") { $0.number("price").map { PriceFormat.price($0, currency: currency) } },
            row("Day change") { $0.number("changePercentage").map { PriceFormat.percent($0) } },
            row("52-week low") { $0.number("week52Low").map { PriceFormat.price($0, currency: currency) } },
            row("52-week high") { $0.number("week52High").map { PriceFormat.price($0, currency: currency) } },
            row("Sector") { $0.text("sector") },
            row("Industry") { $0.text("industry") },
        ].compactMap { $0 }
        return (top.isEmpty ? [] : [ComparisonGroup(title: "At a glance", rows: top)])
            + StockFigures.compare(first, second, market: pair.first.market)
    }

    public func load() async {
        for attempt in 0...3 {
            async let first = read(pair.first)
            async let second = read(pair.second)
            let answers = await [first, second]
            guard !Task.isCancelled else { isRefreshing = false; return }
            for (stock, answer) in zip([pair.first, pair.second], answers) {
                if case let .success((fresh?, _)) = answer { data[stock] = fresh }
            }
            let failures = zip([pair.first, pair.second], answers).compactMap { stock, answer -> (String, any Error)? in
                if case let .failure(error) = answer { (stock.symbol, error) } else { nil }
            }
            if failures.count == 2, data.isEmpty {
                state = .failed(Self.text(failures[0].1))
                isRefreshing = false
                return
            }
            state = .loaded
            message = failures.first.map { "The figures of \($0.0) could not be loaded. \(Self.text($0.1))" }
            isRefreshing = attempt < 3 && answers.contains { if case let .success((_, refreshing)) = $0 { refreshing } else { false } }
            guard isRefreshing else { return }
            do { try await Task.sleep(for: repollDelay) } catch { isRefreshing = false; return }
        }
    }

    private typealias Answer = Result<(StockMarketData?, Bool), any Error>

    private func read(_ stock: StockRef) async -> Answer {
        do {
            let answer = try await service.data(market: stock.market, symbol: stock.symbol)
            return .success((answer.data, answer.isRefreshing))
        } catch {
            return .failure(error)
        }
    }

    private static func text(_ error: any Error) -> String { (error as? APIError)?.userMessage ?? error.localizedDescription }
}

import Foundation
import Observation

/// Two stocks of the same market to look at side by side.
public struct StockPair: Hashable, Sendable {
    public let first: StockRef
    public let second: StockRef

    public init(first: StockRef, second: StockRef) {
        self.first = first
        self.second = second
    }
}

/// One side of a comparison: its latest figures and its saved analysis, each loaded on its own.
@MainActor @Observable
public final class CompareSideModel: Identifiable {
    public let item: CompareItem
    public let analysis: AnalysisViewModel
    public private(set) var isLoadingFigures = false
    /// Why the figures could not be loaded; figures loaded earlier stay.
    public private(set) var message: String?
    private(set) var stock: StockMarketData?
    private(set) var fund: FundDetail?

    private let services: CompareServices
    private let repollDelay: Duration

    init(item: CompareItem, services: CompareServices, repollDelay: Duration) {
        self.item = item
        self.services = services
        self.repollDelay = repollDelay
        analysis = AnalysisViewModel(subject: item.subject, service: services.analyses)
    }

    /// The price and the day's change for the heading; nil without a price.
    public var price: String? {
        if let fund { return fund.nav.map { PriceFormat.price($0, currency: "INR") } }
        guard let stock, let market = item.stock?.market else { return nil }
        return stock.number("price").map { PriceFormat.price($0, currency: market == .us ? "USD" : "INR") }
    }
    public var dayChange: Double? { stock?.number("changePercentage") }

    public func load() async {
        async let figures: Void = loadFigures()
        async let saved: Void = analysis.load()
        _ = await (figures, saved)
    }

    /// Asks again a few times while the backend refreshes the figures.
    private func loadFigures() async {
        isLoadingFigures = true
        defer { isLoadingFigures = false }
        do {
            if case let .fund(code, _) = item.subject {
                fund = try await services.funds.fund(code: code)
            } else if let ref = item.stock {
                for attempt in 0...3 {
                    let answer = try await services.stocks.data(market: ref.market, symbol: ref.symbol)
                    if let fresh = answer.data { stock = fresh }
                    message = nil
                    guard answer.isRefreshing, attempt < 3 else { return }
                    try await Task.sleep(for: repollDelay)
                }
            }
            message = nil
        } catch {
            guard !Task.isCancelled else { return }
            message = (error as? APIError)?.userMessage ?? error.localizedDescription
        }
    }
}

/// Two items of one kind and market: their latest figures, and their AI analyses topic by topic. It asks an AI only through
/// `CompareSideModel.analysis.generate()`.
@MainActor @Observable
public final class CompareViewModel {
    public private(set) var kind: CompareKind
    public private(set) var market: WatchlistMarket
    public private(set) var first: CompareSideModel?
    public private(set) var second: CompareSideModel?
    public let services: CompareServices
    private let repollDelay: Duration

    public init(pair: StockPair? = nil, services: CompareServices, repollDelay: Duration = .seconds(3)) {
        kind = .stocks
        market = pair?.first.market ?? .us
        self.services = services
        self.repollDelay = repollDelay
        if let pair {
            choose(.stock(pair.first), for: .first)
            choose(.stock(pair.second), for: .second)
        }
    }

    public func side(_ side: CompareSide) -> CompareSideModel? { side == .first ? first : second }
    public var isComplete: Bool { first != nil && second != nil }

    /// Another kind or market empties both sides: they are always alike.
    public func setKind(_ value: CompareKind) {
        guard value != kind else { return }
        kind = value
        (first, second) = (nil, nil)
    }

    public func setMarket(_ value: WatchlistMarket) {
        guard value != market else { return }
        market = value
        if kind.hasMarkets { (first, second) = (nil, nil) }
    }

    /// Something of another kind or market never fills a side.
    public func choose(_ item: CompareItem?, for side: CompareSide) {
        if let item, !item.fits(kind, market) { return }
        let model = item.map { CompareSideModel(item: $0, services: services, repollDelay: repollDelay) }
        if side == .first { first = model } else { second = model }
    }

    public func makeSearch(for side: CompareSide) -> CompareSearchModel {
        CompareSearchModel(kind: kind, market: market, excluded: self.side(side == .first ? .second : .first)?.item, services: services)
    }

    /// The latest figures: price and place first, then the groups of the stock page, or those of the fund page.
    public var figures: [ComparisonGroup] {
        if kind == .funds { return FundDetail.compare(first?.fund, second?.fund) }
        let (left, right) = (first?.stock, second?.stock)
        let currency = market == .us ? "USD" : "INR"
        func row(_ label: String, _ text: (StockMarketData) -> String?) -> ComparisonRow? {
            let values = [left, right].map { $0.flatMap(text) }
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
        return (top.isEmpty ? [] : [ComparisonGroup(title: "At a glance", rows: top)]) + StockFigures.compare(left, right, market: market)
    }

    /// The two AI analyses, topic by topic.
    public var topics: [CompareTopic] {
        guard let order = (first ?? second)?.analysis.order else { return [] }
        return CompareTopic.compare(first?.analysis.parts, second?.analysis.parts, order: order)
    }
}

extension FundDetail {
    private static let returns: Set = ["1 month", "6 months", "1 year", "3 years", "5 years", "10 years"]

    /// The parts of the fund page side by side. Holdings and sectors are matched by name; the managers are left out.
    static func compare(_ first: FundDetail?, _ second: FundDetail?) -> [ComparisonGroup] {
        func facts(_ fund: FundDetail?, _ title: String) -> [CompareFact] {
            (fund?.sections.first { $0.title == title }?.figures ?? []).map { figure in
                switch title {
                case "Returns" where returns.contains(figure.label):
                    // The catalog gives every return over more than a year as a yearly one, so they can be compared.
                    CompareFact(key: figure.label, label: figure.label, value: figure.value, better: .higher)
                case "Returns", "Facts": CompareFact.named(figure.label, figure.value)
                default:
                    plain(figure.label.replacing(#/^\d+\. /#, with: ""), figure.value)
                }
            }
        }
        func plain(_ name: String, _ value: String) -> CompareFact { CompareFact(key: name.lowercased(), label: name, value: value) }
        return ["Returns", "Facts", "Top holdings", "Sectors", "Assets"].compactMap { title in
            let rows = CompareFact.rows(facts(first, title), facts(second, title))
            return rows.isEmpty ? nil : ComparisonGroup(title: title, rows: rows)
        }
    }
}

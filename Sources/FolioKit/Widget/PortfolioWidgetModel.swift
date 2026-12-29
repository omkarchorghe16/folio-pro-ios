import Foundation
import Observation

/// Keeps the widget's figures in step with the Portfolio screen, and removes them when the sign in ends.
@MainActor @Observable
public final class PortfolioWidgetModel {
    /// The account's "Hide amounts when the app opens"; nil until it is known, and then no amount is written.
    public private(set) var amountsHidden: Bool?
    private let store: any PortfolioSnapshotStoring
    private let reload: @MainActor () -> Void

    /// `reload` asks iOS to draw the widget again.
    public init(store: any PortfolioSnapshotStoring = InMemoryPortfolioSnapshotStore(), reload: @escaping @MainActor () -> Void = {}) {
        self.store = store
        self.reload = reload
        amountsHidden = store.load()?.amountsHidden
    }

    public func setAmountsHidden(_ hidden: Bool) {
        amountsHidden = hidden
        var snapshot = store.load() ?? PortfolioSnapshot()
        snapshot.amountsHidden = hidden
        write(snapshot)
    }

    /// Takes over each market whose figures are complete; a market that failed keeps its earlier figures and their time.
    /// `savedAt` is the time of the offline copy when the app shows one.
    public func update(from models: [PortfolioViewModel], savedAt: Date?) {
        var snapshot = store.load() ?? PortfolioSnapshot()
        snapshot.amountsHidden = amountsHidden ?? true
        for model in models where model.isPriced {
            snapshot.markets.removeAll { $0.market == model.market }
            if let market = model.widgetFigures(savedAt: savedAt) { snapshot.markets.append(market) }
        }
        snapshot.markets.sort { $0.market == .us && $1.market != .us }
        write(snapshot)
    }

    public func clear() {
        amountsHidden = nil
        guard store.load() != nil else { return }
        store.save(nil)
        reload()
    }

    private func write(_ new: PortfolioSnapshot) {
        var snapshot = new
        if amountsHidden != false { snapshot.markets = snapshot.markets.map(\.withoutAmounts) }
        guard snapshot != store.load() else { return }
        store.save(snapshot)
        reload()
    }
}

extension PortfolioViewModel {
    /// The entries, the holdings and their prices are all in.
    public var isPriced: Bool { state == .loaded && !isUpdatingPrices && pricedAt != nil }

    /// Nil for a market without entries and holdings.
    func widgetFigures(savedAt: Date?) -> PortfolioSnapshot.Market? {
        guard let pricedAt, let valuation, let totals = valuation.summary.totals else { return nil }
        // Only the holdings that are part of the total: a typed Stocks or ETFs amount has no day change.
        let counted = rows.filter { row in
            HeldAssetType.allCases.contains { $0.holdingType == row.holding.assetType && valuation.sources[$0]?.usesHoldings == true }
        }
        let day = DayChange(rows: counted)
        return .init(market: market, currency: currency, value: totals.currentValue, dayChange: day?.amount,
                     dayChangePercent: day?.percent, asOf: savedAt.map { min($0, pricedAt) } ?? pricedAt)
    }
}

/// Changes whenever the widget has something new to show.
public struct PortfolioWidgetTrigger: Equatable, Sendable {
    let pricedAt: [Date?]
    let totals: [Double?]
    let isPriced: [Bool]
    let amountsHidden: Bool?

    @MainActor public init(models: [PortfolioViewModel], widget: PortfolioWidgetModel) {
        pricedAt = models.map(\.pricedAt)
        totals = models.map { $0.valuation?.summary.totals?.currentValue }
        isPriced = models.map(\.isPriced)
        amountsHidden = widget.amountsHidden
    }
}

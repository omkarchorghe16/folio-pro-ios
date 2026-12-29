import Foundation
import Observation

/// What the Allocation, Rebalance and Performance parts of one market need besides the prices: company figures (size, beta,
/// 52-week range), the types of the ETFs, and the person's plan.
@MainActor @Observable
public final class HoldingInsightsModel {
    public let market: WatchlistMarket
    public private(set) var facts: [String: HoldingFacts] = [:]
    public private(set) var etfTypes: [String: [String]] = [:]
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var plan: PortfolioPlan

    private var loadedSymbols: Set<String> = []
    private let marketData: any MarketDataServicing
    private let etfs: any EtfCatalogServicing
    private let store: any PortfolioPlanStoring
    private let repollDelay: Duration

    public init(market: WatchlistMarket, marketData: any MarketDataServicing, etfs: any EtfCatalogServicing,
                store: any PortfolioPlanStoring, repollDelay: Duration = .seconds(3)) {
        self.market = market
        self.marketData = marketData
        self.etfs = etfs
        self.store = store
        self.repollDelay = repollDelay
        plan = store.load(market: market) ?? PortfolioPlan()
    }

    /// Asks once per set of holdings, also when another part is opened; a failed read is tried again the next time.
    public func load(_ holdings: [StockHolding]) async {
        let symbols = Set(holdings.map(\.symbol))
        guard !symbols.isEmpty, symbols != loadedSymbols else { return }
        isLoading = true
        error = nil
        async let types = holdings.contains { $0.assetType == "ETF" } ? typesBySymbol() : [:]
        do {
            try await QuotePolling.poll(service: marketData, market: market, symbols: symbols.sorted(), repollDelay: repollDelay,
                                        details: true) { batch in
                for quote in batch.quotes { self.facts[quote.symbol.uppercased()] = HoldingFacts(quote: quote) }
            }
            etfTypes = await types
            loadedSymbols = symbols
        } catch {
            if !Task.isCancelled, !(error is CancellationError) {
                self.error = "Company figures could not be loaded. " + ((error as? APIError)?.userMessage ?? error.localizedDescription)
            }
        }
        isLoading = false
    }

    private func typesBySymbol() async -> [String: [String]] {
        guard let catalog = try? await etfs.catalog(market: market) else { return [:] }
        let types = catalog.categories.filter { $0.kind == "TYPE" }
        return Dictionary(catalog.etfs.map { etf in (etf.symbol, types.filter { $0.etfIds.contains(etf.id) }.map(\.name)) },
                          uniquingKeysWith: { first, _ in first })
    }

    public func sizes(_ rows: [HoldingRow], basis: AllocationBasis) -> SizeAllocation {
        SizeAllocation(market: market, rows: rows, basis: basis, facts: facts, etfTypes: etfTypes, picks: plan.picks)
    }

    public func valued(_ rows: [HoldingRow]) -> [ValuedHolding] { ValuedHolding.list(rows, etfTypes: etfTypes) }

    /// Nil takes the size back.
    public func pick(_ size: SizeGroup?, for symbol: String) {
        plan.picks[symbol] = size
        store.save(plan, market: market)
    }

    /// The typed targets and limits, or why they cannot be saved. A blank target means none; a blank limit keeps the usual one.
    public func savePlan(targets: [SizeGroup: String], maxHolding: String, maxSector: String,
                         decimalSeparator: String = Locale.current.decimalSeparator ?? ".") -> String? {
        func percent(_ text: String) -> Double?? {
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return .some(nil) }
            guard let typed = AmountInput.parse(text, integerDigits: 3, fractionDigits: 2, decimalSeparator: decimalSeparator),
                  typed <= 100 else { return nil }
            return NSDecimalNumber(decimal: typed).doubleValue
        }
        var changed = plan
        changed.targets = [:]
        for (size, text) in targets {
            guard let target = percent(text) else { return "\(size.name): enter a percent from 0 to 100, or leave it blank." }
            changed.targets[size] = target
        }
        guard changed.targets.values.reduce(0, +) <= 100 else { return "The three targets add up to more than 100%." }
        guard let holding = percent(maxHolding), let sector = percent(maxSector), holding != 0, sector != 0 else {
            return "The limits must be a percent above 0, up to 100."
        }
        changed.maxHolding = holding ?? PortfolioPlan().maxHolding
        changed.maxSector = sector ?? PortfolioPlan().maxSector
        plan = changed
        store.save(plan, market: market)
        return nil
    }
}

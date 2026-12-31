import Foundation
import Observation

/// The person's SIPs, lump sums and sales with each fund's NAV, category and companies and the SIP instalments.
@MainActor @Observable
public final class OwnFundsModel {
    public enum State: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    /// Loaded when the purchases are known; the funds' details can still be on their way (`isLoadingFunds`).
    public private(set) var state: State = .idle
    public private(set) var isLoadingFunds = false
    public private(set) var actionError: String?
    /// Without the sales, everything bought still counts as held.
    public private(set) var salesError: String?

    /// As bought, before any sale.
    public private(set) var entries: [FundEntry] = []
    public private(set) var sales: [FundSale] = []
    /// What is still held, largest invested first.
    public private(set) var positions: [FundPosition] = []
    /// Newest first.
    public private(set) var sold: [SoldFund] = []
    public private(set) var totals = FundTotals()
    public private(set) var soldTotals = FundSalesTotals()
    /// What the running SIPs invest each month.
    public private(set) var monthlySips = 0.0
    private var pairs: [FundPair] = []
    /// The companies of each fund, by scheme code. Matching their names takes a moment, so it is done once per load.
    private var companies: [String: [String: FundCompany]] = [:]

    private var purchases: [FundPurchase] = []
    /// By scheme code, also of funds that are all sold.
    private var funds: [String: FundDetail] = [:]
    /// By purchase id; missing when an entry needs none or they could not be read.
    private var instalments: [Int: [FundInstalment]] = [:]
    private var generation = 0

    public let service: any OwnFundsServicing
    private let catalog: any MutualFundServicing
    private let fixedToday: String?

    public init(service: any OwnFundsServicing, catalog: any MutualFundServicing, today: String? = nil) {
        self.service = service
        self.catalog = catalog
        fixedToday = today
    }

    public var today: String { fixedToday ?? FundDay.text() }
    public var isEmpty: Bool { positions.isEmpty && sold.isEmpty }

    /// Funds whose details could not be loaded; they have no value and no category.
    public var failedFunds: [String] { isLoadingFunds ? [] : positions.filter { $0.fund == nil }.map(\.name) }

    /// Funds whose units had to come from past NAVs, which could not be read.
    public var withoutPastNavs: [String] {
        guard !isLoadingFunds else { return [] }
        var seen: Set<String> = []
        return purchases.filter { $0.instalmentQuery != nil && instalments[$0.id] == nil }.map(\.fundName).filter { seen.insert($0).inserted }
    }

    public func patterns(money: @escaping (Double) -> String) -> [FundPattern] {
        FundPatterns(positions: positions, sold: sold, funds: funds, pairs: pairs, money: money).all
    }

    public func splits(_ basis: AllocationBasis) -> FundSplits { FundSplits(positions, basis: basis) }

    /// Companies held through several funds, or through a fund and as one of these stocks.
    public func repeatedCompanies(stocks: [HoldingRow], basis: AllocationBasis) -> [FundSlice] {
        RepeatedCompanies.all(positions, companies: companies, stocks: stocks, basis: basis)
    }

    /// Loaded funds without any shares in their published portfolio, such as debt funds.
    public var fundsWithoutShares: [String] {
        var seen: Set<String> = []
        return positions.filter { $0.fund != nil && companies[$0.plan.schemeCode]?.isEmpty != false && seen.insert($0.plan.schemeCode).inserted }
            .map(\.name)
    }

    /// What is already shown stays while loading and when it fails.
    public func load() async {
        generation += 1
        let mine = generation
        if state != .loaded { state = .loading }
        do {
            async let boughtAnswer = service.purchases()
            async let soldAnswer = try? service.sales()
            let (bought, soldNow) = try await (boughtAnswer, soldAnswer)
            guard mine == generation else { return }
            purchases = bought
            sales = soldNow ?? sales
            salesError = soldNow == nil ? "Your sales could not be loaded, so units you sold may still count as held." : nil
            actionError = nil
            isLoadingFunds = !bought.isEmpty
            state = .loaded
            workOut()
        } catch is CancellationError {
            if mine == generation, state == .loading { state = .idle }
            return
        } catch {
            guard mine == generation else { return }
            if state == .loaded { actionError = Self.message(error) } else { state = .failed(Self.message(error)) }
            return
        }
        let (details, bought) = await readDetails(purchases)
        guard mine == generation else { return }
        funds.merge(details) { _, new in new }
        companies = funds.mapValues { FundCompany.all(of: $0) }
        // Not added to the known ones: a changed entry has other instalments.
        instalments = bought
        isLoadingFunds = false
        workOut()
    }

    private enum Detail: Sendable {
        case fund(String, FundDetail?)
        case instalments(Int, [FundInstalment]?)
    }

    /// What cannot be read is left out, so that the others still show.
    private func readDetails(_ purchases: [FundPurchase]) async -> ([String: FundDetail], [Int: [FundInstalment]]) {
        let (service, catalog) = (service, catalog)
        return await withTaskGroup(of: Detail.self) { group in
            for code in Set(purchases.map(\.schemeCode)) {
                group.addTask { .fund(code, try? await catalog.fund(code: code)) }
            }
            for purchase in purchases {
                guard let query = purchase.instalmentQuery else { continue }
                let id = purchase.id
                group.addTask { .instalments(id, try? await service.instalments(query)) }
            }
            var details: [String: FundDetail] = [:]
            var bought: [Int: [FundInstalment]] = [:]
            for await detail in group {
                switch detail {
                case let .fund(code, fund): details[code] = fund
                case let .instalments(id, found): bought[id] = found
                }
            }
            return (details, bought)
        }
    }

    private func workOut() {
        let today = today
        entries = purchases.map { $0.entry(instalments: instalments[$0.id], today: today) }
        let result = FundSales.apply(sales, to: entries, today: today)
        sold = result.sold
        positions = FundPosition.all(result.held, funds: funds)
        totals = FundTotals(positions)
        soldTotals = FundSalesTotals(sold)
        monthlySips = purchases.sum { $0.isRunningSip(today: today) ? $0.sipAmount ?? 0 : 0 }
        pairs = FundPair.all(positions, companies: companies)
    }

    public func remove(_ purchase: FundPurchase) async {
        await change("The investment could not be removed.") {
            try await self.service.delete(purchase: purchase.id)
            self.purchases.removeAll { $0.id == purchase.id }
        }
    }

    /// The units of the sale are held again.
    public func undo(_ sale: FundSale) async {
        await change("The sale could not be undone.") {
            try await self.service.delete(sale: sale.id)
            self.sales.removeAll { $0.id == sale.id }
        }
    }

    private func change(_ failure: String, _ action: () async throws -> Void) async {
        actionError = nil
        do {
            try await action()
            workOut()
        } catch {
            actionError = "\(failure) \(Self.message(error))"
        }
    }

    public func purchaseForm(_ plan: FundPlanRef, saved: FundPurchase? = nil) -> FundPurchaseFormModel {
        FundPurchaseFormModel(service: service, plan: plan, saved: saved, today: today)
    }

    public func saleForm(_ plan: FundPlanRef, sale: FundSale? = nil) -> FundSaleFormModel {
        FundSaleFormModel(service: service, plan: plan, entries: entries, sales: sales, sale: sale, today: today)
    }

    /// The plan of a sale, with its latest NAV when known.
    public func plan(of sale: FundSale) -> FundPlanRef {
        let latest = funds[sale.schemeCode]?.latestNav(of: sale.planType)
        return FundPlanRef(schemeCode: sale.schemeCode, plan: sale.planType, name: sale.fundName, nav: latest?.nav, navDate: latest?.date)
    }

    static func message(_ error: any Error) -> String { (error as? APIError)?.userMessage ?? error.localizedDescription }
}

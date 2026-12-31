import Foundation
import Observation

/// Records that all or some units of a fund were sold, or changes such a sale. The purchases stay as they are.
@MainActor @Observable
public final class FundSaleFormModel: Identifiable {
    public private(set) var saleDate: String
    public private(set) var isAll = true
    private var typedUnits = ""
    /// Nil while the amount follows from the units and the NAV.
    private var typedAmount: String?
    public private(set) var isSaving = false
    public private(set) var error: String?
    /// The NAV of `day`; loading while that is not the day of the sale.
    private var dayNav: (day: String, nav: Double?, navDate: String?)?

    public let plan: FundPlanRef
    public let sale: FundSale?
    public let today: String
    /// The fund goes on adding units every month.
    public let hasRunningSip: Bool
    private let entries: [FundEntry]
    private let otherSales: [FundSale]
    private let service: any OwnFundsServicing
    private let separator: String

    /// `entries`: as bought, before any sale. `sales`: all of them.
    public init(service: any OwnFundsServicing, plan: FundPlanRef, entries: [FundEntry], sales: [FundSale], sale: FundSale? = nil,
                today: String = FundDay.text(), decimalSeparator: String = Locale.current.decimalSeparator ?? ".") {
        self.service = service
        self.plan = plan
        self.entries = entries
        self.sale = sale
        self.today = today
        separator = decimalSeparator
        otherSales = sales.filter { $0.id != sale?.id }
        hasRunningSip = entries.contains { $0.purchase.planKey == plan.key && $0.purchase.isRunningSip(today: today) }
        saleDate = sale?.saleDate ?? today
        if let sale {
            isAll = false
            typedUnits = FundPurchaseForm.text(sale.units, decimalSeparator)
            typedAmount = FundPurchaseForm.text(sale.amount, decimalSeparator)
        }
    }

    public private(set) var hasChanges = false

    public var available: Double { FundSales.availableUnits(entries, otherSales: otherSales, key: plan.key, on: saleDate) }
    public var units: String { isAll ? FundPurchaseForm.text(available, separator) : typedUnits }
    public var amount: String {
        if let typedAmount { return typedAmount }
        guard let units = soldUnits, let nav = dayNav?.day == saleDate ? dayNav?.nav : nil else { return "" }
        return AmountInput.text(Decimal(rounding: units.double * nav, places: FundPurchaseForm.amountPlaces), decimalSeparator: separator)
    }

    private var soldUnits: Decimal? { FundPurchaseForm.positive(units, FundPurchaseForm.unitPlaces, separator) }

    public func set(saleDate: String) {
        guard saleDate != self.saleDate else { return }
        self.saleDate = saleDate
        refillAmount()
    }

    public func set(isAll: Bool) {
        guard isAll != self.isAll else { return }
        self.isAll = isAll
        refillAmount()
    }

    public func set(units: String) {
        guard units != self.units else { return }
        typedUnits = units
        refillAmount()
    }

    /// A text field also reports the text it already shows, which is not something the person typed.
    public func set(amount: String) {
        guard amount != self.amount else { return }
        typedAmount = amount
        hasChanges = true
        error = nil
    }

    /// An emptied amount stays empty while the person types another one, and is worked out again for other units or another day.
    private func refillAmount() {
        hasChanges = true
        error = nil
        if typedAmount?.allSatisfy(\.isWhitespace) == true { typedAmount = nil }
    }

    /// The NAV of the day, or the latest one when the day has none yet. Call when `saleDate` changes.
    public func lookUpNav(pause: Duration = .milliseconds(300)) async {
        let day = saleDate
        try? await Task.sleep(for: pause)
        guard !Task.isCancelled else { return }
        let found = try? await service.instalments(InstalmentQuery(schemeCode: plan.schemeCode, plan: plan.plan, amount: 1, startDate: day, endDate: day))
        guard !Task.isCancelled, day == saleDate else { return }
        if let first = found?.first {
            dayNav = (day, first.nav, first.navDate)
        } else if let nav = plan.nav, let navDate = plan.navDate, day >= navDate {
            dayNav = (day, nav, navDate)
        } else {
            dayNav = (day, nil, nil)
        }
    }

    private var reading: (request: FundSaleRequest?, problem: String?) {
        if saleDate > today { return (nil, "Enter the date of the sale, today or earlier.") }
        if available == 0 {
            return (nil, "No units are known that you could have sold on that day. Check the date, or add the units under Investments.")
        }
        guard let units = soldUnits else { return (nil, "Units must be a number above 0 with at most 4 decimals.") }
        if units.double > available + FundSales.noUnits { return (nil, "You could sell at most \(FundFormat.units(available)) units on that day.") }
        guard let amount = FundPurchaseForm.positive(amount, FundPurchaseForm.amountPlaces, separator) else {
            return (nil, "Enter the amount you received, above 0 with at most 2 decimals.")
        }
        return (FundSaleRequest(saleDate: saleDate, units: units, amount: amount), nil)
    }

    /// The NAV of the day, and what the sale comes to.
    public var preview: String {
        guard let dayNav, dayNav.day == saleDate else { return "Reading the NAV of that day…" }
        let navText = dayNav.nav.map { "NAV on \(FundDay.shown(dayNav.navDate)): \(FundFormat.nav($0)). " }
            ?? "No NAV is known for that day; enter what you received. "
        guard let request = reading.request else { return navText }
        let draft = FundSale(id: sale?.id ?? .max, schemeCode: plan.schemeCode, fundName: plan.name, planType: plan.plan,
                             saleDate: request.saleDate, units: request.units.double, amount: request.amount.double)
        let own = FundSales.apply(otherSales + [draft], to: entries, today: today).sold.first { $0.id == draft.id }
        guard let cost = own?.cost, let profit = own?.gain.profit else { return navText }
        return "\(navText)These units cost \(FundFormat.money(cost)): a \(profit < 0 ? "loss" : "profit") of \(FundFormat.money(abs(profit))) "
            + "(\(PriceFormat.percent(own?.gain.profitPercent)))."
    }

    /// True when saved.
    public func save() async -> Bool {
        guard !isSaving else { return false }
        let (request, problem) = reading
        error = problem
        guard var request else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            if let sale {
                try await service.update(sale: sale.id, request)
            } else {
                request.schemeCode = plan.schemeCode
                request.fundName = String(plan.name.prefix(255))
                request.planType = plan.plan
                try await service.create(request)
            }
            return true
        } catch {
            self.error = OwnFundsModel.message(error)
            return false
        }
    }
}

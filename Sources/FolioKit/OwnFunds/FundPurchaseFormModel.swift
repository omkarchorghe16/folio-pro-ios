import Foundation
import Observation

/// Past NAVs for what is being typed. `query` says what they were asked for: an answer for another date must not be used.
private struct PastNavs {
    enum State { case none, loading, ready, failed }
    var state = State.none
    var query: InstalmentQuery?
    var instalments: [FundInstalment]?
}

/// Records a SIP or a lump sum in a mutual fund, or changes one. Nothing is ordered anywhere.
@MainActor @Observable
public final class FundPurchaseFormModel: Identifiable {
    public var form: FundPurchaseForm
    /// A new monthly amount counts from the next instalment on; the past stays as it is.
    public var isFromNext = true
    public private(set) var isSaving = false
    public private(set) var error: String?
    /// What was saved for this fund before, in words, so that a SIP is not entered twice.
    public private(set) var savedBefore: [String] = []

    public let plan: FundPlanRef
    public let saved: FundPurchase?
    public let today: String
    private let opened: FundPurchaseForm
    private var typed = PastNavs()
    private var past = PastNavs()
    private let service: any OwnFundsServicing
    private let separator: String

    public init(service: any OwnFundsServicing, plan: FundPlanRef, saved: FundPurchase? = nil, today: String = FundDay.text(),
                decimalSeparator: String = Locale.current.decimalSeparator ?? ".") {
        self.service = service
        self.plan = plan
        self.saved = saved
        self.today = today
        separator = decimalSeparator
        var form = FundPurchaseForm(plan: plan.plan, type: .lumpSum, purchaseDate: today, sipEndDate: today)
        if let saved {
            form.type = saved.investmentType
            form.purchaseDate = saved.purchaseDate
            form.sipAmount = FundPurchaseForm.text(saved.sipAmount, decimalSeparator)
            form.isRunning = saved.sipEndDate == nil
            form.sipEndDate = saved.sipEndDate ?? today
            form.amount = FundPurchaseForm.text(saved.amount, decimalSeparator)
            form.units = FundPurchaseForm.text(saved.units, decimalSeparator)
        }
        self.form = form
        opened = form
    }

    public var hasChanges: Bool { form != opened }
    public var isSip: Bool { form.type == .sip }

    /// The average price: as typed, or as it follows from amount and units.
    public var price: String {
        if let typed = form.typedPrice { return typed }
        guard let amount = FundPurchaseForm.positive(form.amount, FundPurchaseForm.amountPlaces, separator),
              let units = FundPurchaseForm.positive(form.units, FundPurchaseForm.unitPlaces, separator) else { return "" }
        return FundPurchaseForm.text(amount.double / units.double, separator)
    }

    private var hasNewTotals: Bool { form.amount != opened.amount || form.units != opened.units || form.typedPrice != nil }

    /// Totals from a new statement count up to now, not up to the day of the old ones.
    public var totalsDate: String { form.totalsDate ?? (hasNewTotals ? today : saved?.totalsDate ?? today) }

    /// The monthly amount of a saved SIP was changed and its totals were not.
    public var hasNewSipAmount: Bool {
        isSip && opened.type == .sip && !opened.sipAmount.isEmpty && !form.sipAmount.isEmpty && form.sipAmount != opened.sipAmount && !hasNewTotals
    }

    private var reading: FundPurchaseForm.Reading {
        var form = form
        form.totalsDate = totalsDate
        return form.read(today: today, nav: isSip ? nil : navs.instalments?.first?.nav, separator: separator)
    }

    /// What to ask past NAVs for. The day's NAV is asked for also when only the units of a lump sum are typed.
    public var query: InstalmentQuery? {
        if isSip { return reading.request?.draft(schemeCode: plan.schemeCode).instalmentQuery }
        guard let day = form.purchaseDate, day <= today else { return nil }
        let amount = FundPurchaseForm.positive(form.amount, FundPurchaseForm.amountPlaces, separator)?.double ?? 1
        return InstalmentQuery(schemeCode: plan.schemeCode, plan: form.plan, amount: amount, startDate: day, endDate: day)
    }

    /// Loading until the answer is the one for what is typed now.
    private var navs: PastNavs {
        guard let query else { return PastNavs() }
        return typed.query == query ? typed : PastNavs(state: .loading)
    }

    /// Call when `query` changes; `pause` lets the person finish typing.
    public func lookUp(pause: Duration = .milliseconds(400)) async {
        guard let query else { return }
        try? await Task.sleep(for: pause)
        guard !Task.isCancelled else { return }
        let found = await read(query)
        if !Task.isCancelled { typed = found }
    }

    /// What the saved SIP came to so far, and what was saved for the fund before. Call when the popup opens.
    public func loadPast() async {
        if let saved {
            guard saved.investmentType == .sip, let query = saved.instalmentQuery else { return }
            past.state = .loading
            past = await read(query)
        } else if let all = try? await service.purchases() {
            savedBefore = all.filter { $0.schemeCode == plan.schemeCode }.map { $0.label(today: today) }
        }
    }

    private func read(_ query: InstalmentQuery) async -> PastNavs {
        let instalments = try? await service.instalments(query)
        return PastNavs(state: instalments == nil ? .failed : .ready, query: query, instalments: instalments)
    }

    /// What the form comes to, in words.
    public var preview: String {
        let navs = navs
        switch navs.state {
        case .loading: return "Reading past NAVs…"
        case .failed: return "Past NAVs of this plan are not available now. You can save; enter the units if you know them."
        case .none, .ready: break
        }
        let day = isSip ? nil : navs.instalments?.first
        let dayText = day.map { "NAV on \(FundDay.shown($0.navDate)): \(FundFormat.nav($0.nav)). " } ?? ""
        guard let request = reading.request else { return dayText }
        if hasNewSipAmount && isFromNext { return "What you have so far stays as it is; the new amount is added every month from now on." }
        let entry = request.draft(schemeCode: plan.schemeCode).entry(instalments: navs.instalments, today: today)
        guard let units = entry.units, units > 0 else {
            guard navs.state == .ready, navs.instalments?.isEmpty == true else { return dayText }
            return isSip ? "No instalment has a NAV yet." : "No NAV is known for that day."
        }
        return "\(dayText)\(isSip ? "So far" : "This comes to"): \(FundFormat.money(entry.invested)) invested, \(FundFormat.units(units)) units, "
            + "average price \(FundFormat.nav((entry.valuedInvested / units * 100).rounded() / 100))."
    }

    /// True when saved.
    public func save() async -> Bool {
        guard !isSaving else { return false }
        error = reading.problem
        guard var request = reading.request else { return false }
        if let saved, hasNewSipAmount, isFromNext {
            guard past.state != .loading, past.state != .failed else {
                error = "What the SIP came to so far is not known yet. Enter your totals, or try again in a moment."
                return false
            }
            request.keep(saved.entry(instalments: past.instalments, today: today))
        }
        isSaving = true
        defer { isSaving = false }
        do {
            if let saved {
                try await service.update(purchase: saved.id, request)
            } else {
                request.schemeCode = plan.schemeCode
                request.fundName = String(plan.name.prefix(255))
                try await service.create(request)
            }
            return true
        } catch {
            self.error = OwnFundsModel.message(error)
            return false
        }
    }
}

extension FundPurchaseRequest {
    /// A new monthly amount from the next instalment on: what the SIP came to so far is kept as its totals, so that the past is not
    /// worked out again with the new amount.
    mutating func keep(_ past: FundEntry) {
        guard let until = past.countedUntil, let pastUnits = past.units else { return }
        amount = Decimal(rounding: past.invested, places: FundPurchaseForm.amountPlaces)
        units = Decimal(rounding: pastUnits, places: FundPurchaseForm.unitPlaces)
        totalsDate = until
    }
}

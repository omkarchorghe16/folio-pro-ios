import Foundation

/// The fields of the purchase popup, and how they become an entry. The rules are those of the web app's `mf-purchase-form.ts`.
public struct FundPurchaseForm: Equatable, Sendable {
    static let amountPlaces = 2, unitPlaces = 4
    /// Amount, units and average price are rounded on statements, and stamp duty is taken off.
    private static let largestDifference = 0.01

    public var plan: FundPlan
    /// Nil when the person did not say (an older entry).
    public var type: FundInvestmentType?
    /// Nil when not known.
    public var purchaseDate: String?
    public var sipAmount = ""
    public var isRunning = true
    public var sipEndDate: String
    public var amount = ""
    public var units = ""
    /// Average NAV paid; nil while it follows from amount and units.
    public var typedPrice: String?
    /// Up to when a SIP's amount and units count.
    public var totalsDate: String?

    enum Reading: Equatable {
        case request(FundPurchaseRequest)
        case problem(String)

        var request: FundPurchaseRequest? { if case let .request(request) = self { request } else { nil } }
        var problem: String? { if case let .problem(text) = self { text } else { nil } }
    }

    /// `nav`: of the lump sum's day.
    func read(today: String, nav: Double?, separator: String) -> Reading {
        let isSip = type == .sip
        let totals: (amount: Decimal?, units: Decimal?)
        switch readTotals(nav: isSip ? nil : nav, separator) {
        case let .failure(problem): return .problem(problem.text)
        case let .success(found): totals = found
        }
        let hasTotals = totals.amount != nil || totals.units != nil
        let monthly = isSip ? Self.positive(sipAmount, Self.amountPlaces, separator) : nil
        let end = isSip && !isRunning ? sipEndDate : nil
        let totalsDay = isSip && hasTotals ? totalsDate ?? today : nil
        let checks: [(isWrong: Bool, problem: String)] = [
            (purchaseDate.map { $0 > today } ?? false, "The date must be today or earlier."),
            (isSip && !Self.isBlank(sipAmount) && monthly == nil, "The SIP amount must be a number above 0 with at most 2 decimals."),
            (end.map { $0 > today } ?? false, "Enter the date of the last instalment, today or earlier."),
            (Self.isBefore(end, purchaseDate), "The last instalment is before the SIP start date."),
            (isSip && totals.amount == nil && (purchaseDate == nil || monthly == nil),
             "Enter the SIP start date and monthly amount, or the amount invested."),
            (!isSip && totals.amount == nil, "Enter the amount invested, or the units with their average price."),
            (totalsDay.map { $0 > today } ?? false, "Enter up to which date your totals count."),
            (Self.isBefore(totalsDay, purchaseDate), "The date of your totals is before the SIP start date."),
        ]
        if let wrong = checks.first(where: \.isWrong) { return .problem(wrong.problem) }
        return .request(FundPurchaseRequest(planType: plan, investmentType: type, purchaseDate: purchaseDate, amount: totals.amount,
                                            units: totals.units, sipAmount: monthly, sipEndDate: end, totalsDate: totalsDay))
    }

    private struct Problem: Error { let text: String }

    /// Any two of amount, units and average price give the third.
    private func readTotals(nav: Double?, _ separator: String) -> Result<(amount: Decimal?, units: Decimal?), Problem> {
        let price = typedPrice ?? ""
        let paid = Self.positive(amount, Self.amountPlaces, separator)
        let bought = Self.positive(units, Self.unitPlaces, separator)
        let each = Self.positive(price, Self.unitPlaces, separator)
        if !Self.isBlank(amount) && paid == nil { return .failure(Problem(text: "The amount must be a number above 0 with at most 2 decimals.")) }
        if !Self.isBlank(units) && bought == nil { return .failure(Problem(text: "Units must be a number above 0 with at most 4 decimals.")) }
        if !Self.isBlank(price) && each == nil {
            return .failure(Problem(text: "The average price must be a number above 0 with at most 4 decimals."))
        }
        if each != nil, paid == nil, bought == nil { return .failure(Problem(text: "With an average price, enter the units or the amount too.")) }
        if let each, let paid, let bought {
            let product = bought.double * each.double
            if abs(product - paid.double) > paid.double * Self.largestDifference {
                return .failure(Problem(text: "Units × average price is \(FundFormat.money(product)), but the amount is "
                                        + "\(FundFormat.money(paid.double)). Clear one of the three and it is worked out."))
            }
        }
        let cost = (each?.double ?? nav).flatMap { price in bought.map { Decimal(rounding: $0.double * price, places: Self.amountPlaces) } }
        let count = each.flatMap { price in paid.map { Decimal(rounding: $0.double / price.double, places: Self.unitPlaces) } }
        return .success((paid ?? cost, bought ?? count))
    }

    static func positive(_ text: String, _ places: Int, _ separator: String) -> Decimal? {
        AmountInput.parse(text, integerDigits: 12, fractionDigits: places, decimalSeparator: separator).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Without grouping, so that it can be read again. Empty when missing.
    static func text(_ value: Double?, _ separator: String) -> String {
        guard let value, value != 0 else { return "" }
        return AmountInput.text(Decimal(rounding: value, places: unitPlaces), decimalSeparator: separator)
    }

    private static func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
    private static func isBefore(_ day: String?, _ start: String?) -> Bool { day.flatMap { day in start.map { day < $0 } } ?? false }
}

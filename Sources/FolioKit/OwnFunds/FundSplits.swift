import Foundation

/// One part of a split, such as a sector, with the funds in it.
public struct FundSlice: Equatable, Identifiable, Sendable {
    public struct Part: Equatable, Identifiable, Sendable {
        public let id: String
        public let name: String
        /// Nil for an own stock without a quantity or a price.
        public let amount: Double?
        public let share: Double?
    }

    public let name: String
    public let amount: Double
    /// Percent of the total.
    public let share: Double
    /// Largest first.
    public let parts: [Part]
    public var id: String { name }
}

/// Where the money in the funds is (the rules of the web app's `fund-calculations.ts`). Each split is largest first.
public struct FundSplits: Equatable, Sendable {
    public static let notBrokenDown = "Cash and not broken down"
    static let noCategory = "Category not loaded"

    public let byCategory: [FundSlice]
    /// By the category's rule about company size, not by the companies a fund holds today.
    public let bySize: [FundSlice]
    /// Looks through each fund to the sectors it holds. What a fund does not explain is a slice of its own.
    public let bySector: [FundSlice]
    /// Funds without a current value.
    public let leftOut: [String]

    init(_ positions: [FundPosition], basis: AllocationBasis) {
        byCategory = Self.slices(positions, basis) { fund in
            [(fund.map { "\($0.category?.group ?? "Other"): \($0.category?.name ?? "No category")" } ?? Self.noCategory, 100)]
        }
        bySize = Self.slices(positions, basis) { [(Self.size(of: $0), 100)] }
        bySector = Self.slices(positions, basis, partsOf: Self.sectors)
        leftOut = positions.filter { $0.amount(basis) == nil }.map(\.name)
    }

    private static func size(of fund: FundDetail?) -> String {
        guard let fund else { return noCategory }
        guard fund.category?.group == "Equity" else { return "Not equity funds" }
        return switch fund.category?.key {
        case "equity-large-cap": "Large cap"
        case "equity-large-and-midcap": "Large and mid cap"
        case "equity-mid-cap": "Mid cap"
        case "equity-small-cap": "Small cap"
        default: "Any company size"
        }
    }

    private static func sectors(of fund: FundDetail?) -> [(name: String, percent: Double)] {
        // Short positions have a negative weight and are left out; more than 100% (borrowed money) is scaled back.
        let sectors = (fund?.sectorAllocation ?? []).filter { $0.percent > 0 }
        let known = sectors.sum(\.percent)
        let scale = known > 100 ? 100 / known : 1
        let parts = sectors.map { (name: $0.name, percent: $0.percent * scale) }
        return 100 - known > 0.05 ? parts + [(notBrokenDown, 100 - known)] : parts
    }

    private static func slices(_ positions: [FundPosition], _ basis: AllocationBasis,
                               partsOf: (FundDetail?) -> [(name: String, percent: Double)]) -> [FundSlice] {
        let total = positions.sum { $0.amount(basis) ?? 0 }
        func share(_ amount: Double) -> Double { total == 0 ? 0 : amount / total * 100 }
        var names: [String] = []
        var byName: [String: [FundSlice.Part]] = [:]
        for position in positions {
            guard let whole = position.amount(basis) else { continue }
            for (name, percent) in partsOf(position.fund) {
                if byName[name] == nil { names.append(name) }
                let amount = whole * percent / 100
                byName[name, default: []].append(.init(id: position.id, name: position.name, amount: amount, share: share(amount)))
            }
        }
        return names.map { name in
            let parts = byName[name] ?? []
            let amount = parts.sum { $0.amount ?? 0 }
            return FundSlice(name: name, amount: amount, share: share(amount), parts: parts.ordered { ($0.amount ?? 0) > ($1.amount ?? 0) })
        }
        .ordered { $0.amount > $1.amount }
    }
}

/// Companies reached in at least two ways: through several funds, or through a fund and as an own India stock (the rules of the web
/// app's `fund-overlap.ts`). Shares are percent of the mutual funds and the India stocks together. ETFs are left out, because what
/// they hold is not known.
enum RepeatedCompanies {
    static func all(_ positions: [FundPosition], companies: [String: [String: FundCompany]], stocks: [HoldingRow],
                    basis: AllocationBasis) -> [FundSlice] {
        let direct = stocks.filter { $0.holding.assetType == "STOCK" }
        let total = positions.sum { $0.amount(basis) ?? 0 } + direct.sum { $0.amount(basis) ?? 0 }
        func share(_ amount: Double) -> Double { total == 0 ? 0 : amount / total * 100 }

        var names: [String: String] = [:]
        var ways: [String: [String: (name: String, amount: Double?)]] = [:]
        // Both plans of a fund, or two entries of a stock, are one way to hold the company.
        func add(_ key: String, _ company: String, way: String, _ name: String, _ amount: Double?) {
            if names[key] == nil { names[key] = company }
            let known = ways[key]?[way]?.amount
            ways[key, default: [:]][way] = (name, known == nil && amount == nil ? nil : (known ?? 0) + (amount ?? 0))
        }
        for row in direct {
            add(FundCompany.key(row.holding.name), row.holding.name, way: "stock", "Your own shares (\(row.holding.symbol))", row.amount(basis))
        }
        for position in positions {
            let amount = position.amount(basis)
            for (key, company) in companies[position.plan.schemeCode] ?? [:] {
                add(key, company.name, way: position.plan.schemeCode, position.name, amount.map { $0 * company.weight / 100 })
            }
        }
        // In small typed steps: as one expression it takes the compiler of the pipeline too long.
        var found: [FundSlice] = []
        for (key, ways) in ways where ways.count > 1 {
            var parts: [FundSlice.Part] = ways.map { id, way in
                FundSlice.Part(id: id, name: way.name, amount: way.amount, share: way.amount.map(share))
            }
            parts.sort { (first: FundSlice.Part, second: FundSlice.Part) -> Bool in
                let amounts = (first.amount ?? 0, second.amount ?? 0)
                return amounts.0 != amounts.1 ? amounts.0 > amounts.1 : first.name < second.name
            }
            let amount: Double = parts.sum { $0.amount ?? 0 }
            found.append(FundSlice(name: names[key] ?? key, amount: amount, share: share(amount), parts: parts))
        }
        return found.sorted { (first: FundSlice, second: FundSlice) -> Bool in
            first.amount != second.amount ? first.amount > second.amount : first.name < second.name
        }
    }
}

extension FundPosition {
    func amount(_ basis: AllocationBasis) -> Double? { basis == .invested ? invested : currentValue }
}

extension HoldingRow {
    func amount(_ basis: AllocationBasis) -> Double? { basis == .invested ? invested : currentValue }
}

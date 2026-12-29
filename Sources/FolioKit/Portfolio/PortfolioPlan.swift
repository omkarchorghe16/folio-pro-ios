import Foundation

/// What the person aims for in one market, in percent of its stocks and ETFs, and the sizes they gave to holdings the app cannot
/// size. It stays on the phone; the web app keeps its own in the browser.
public struct PortfolioPlan: Codable, Equatable, Sendable {
    public var targets: [SizeGroup: Double]
    public var maxHolding: Double
    public var maxSector: Double
    public var picks: [String: SizeGroup]

    public init(targets: [SizeGroup: Double] = [:], maxHolding: Double = 10, maxSector: Double = 25, picks: [String: SizeGroup] = [:]) {
        self.targets = targets
        self.maxHolding = maxHolding
        self.maxSector = maxSector
        self.picks = picks
    }
}

/// One size of "Target vs actual".
public struct TargetRow: Equatable, Identifiable, Sendable {
    /// Closer than this, in percent points, is on target.
    private static let tolerance = 1.0

    public let size: SizeGroup
    public let share: Double
    public let target: Double?
    /// The money to add (above 0) or trim (below 0), moved between holdings; nil without a target or when on target.
    public let gap: Double?

    public var id: String { size.rawValue }

    public static func list(_ allocation: SizeAllocation, plan: PortfolioPlan) -> [TargetRow] {
        SizeGroup.companies.map { size in
            let share = allocation.slices.first { $0.size == size }?.share ?? 0
            let target = plan.targets[size]
            let points = target.map { $0 - share } ?? 0
            return TargetRow(size: size, share: share, target: target,
                             gap: abs(points) < tolerance ? nil : points / 100 * allocation.total)
        }
    }
}

public protocol PortfolioPlanStoring: Sendable {
    func load(market: WatchlistMarket) -> PortfolioPlan?
    func save(_ plan: PortfolioPlan, market: WatchlistMarket)
}

/// Kept per account.
public struct UserDefaultsPortfolioPlanStore: PortfolioPlanStoring {
    private let userID: Int

    public init(userID: Int) { self.userID = userID }

    private func key(_ market: WatchlistMarket) -> String { "folio.portfolioPlan.\(userID).\(market.rawValue)" }

    public func load(market: WatchlistMarket) -> PortfolioPlan? {
        UserDefaults.standard.data(forKey: key(market)).flatMap { try? JSONDecoder().decode(PortfolioPlan.self, from: $0) }
    }

    public func save(_ plan: PortfolioPlan, market: WatchlistMarket) {
        UserDefaults.standard.set(try? JSONEncoder().encode(plan), forKey: key(market))
    }
}

/// Forgets everything at the next start: demo data and tests.
public final class InMemoryPortfolioPlanStore: PortfolioPlanStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var plans: [WatchlistMarket: PortfolioPlan]

    public init(_ plans: [WatchlistMarket: PortfolioPlan] = [:]) { self.plans = plans }

    public func load(market: WatchlistMarket) -> PortfolioPlan? { lock.withLock { plans[market] } }
    public func save(_ plan: PortfolioPlan, market: WatchlistMarket) { lock.withLock { plans[market] = plan } }
}

import Foundation
import Observation

/// One page of the web app as the signed-in person's role sees it (`GET /api/v1/accounts/features`): the admin chooses, per role,
/// which pages are on and which markets of a page are on.
public struct PageFeature: Decodable, Equatable, Sendable {
    public let key: String
    public let label: String
    public let isEnabled: Bool
    /// False hides the US part of the page; missing counts as on.
    public let usEnabled: Bool?
    public let indiaEnabled: Bool?
    /// The markets the page has ("US", "INDIA"); empty for a page without either.
    public let markets: [String]

    public init(key: String, label: String = "", isEnabled: Bool = true, usEnabled: Bool? = nil, indiaEnabled: Bool? = nil, markets: [String] = []) {
        self.key = key
        self.label = label
        self.isEnabled = isEnabled
        self.usEnabled = usEnabled
        self.indiaEnabled = indiaEnabled
        self.markets = markets
    }

    private enum Keys: String, CodingKey { case key, label, isEnabled, usEnabled, indiaEnabled, markets }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        key = try c.decode(String.self, forKey: .key)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        usEnabled = try c.decodeIfPresent(Bool.self, forKey: .usEnabled)
        indiaEnabled = try c.decodeIfPresent(Bool.self, forKey: .indiaEnabled)
        markets = try c.decodeIfPresent([String].self, forKey: .markets) ?? []
    }

    /// True for the switch of a link to another website, which is in the same list as the pages.
    var isWebsiteLink: Bool { key.hasPrefix("link-") }

    func marketOn(_ market: String) -> Bool { (market == "US" ? usEnabled : indiaEnabled) != false }

    /// On, and (for a page with markets) at least one of its markets on: a page with nothing to show is closed.
    var isOpen: Bool { isEnabled && (markets.isEmpty || markets.contains(where: marketOn)) }
}

public protocol FeaturesServicing: Sendable {
    func features() async throws -> [PageFeature]
}

public struct FeaturesService: FeaturesServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    /// The pages follow the web app's switches, the links to other websites the iOS app's own (Admin > Page and website access on the web).
    public func features() async throws -> [PageFeature] {
        let path = "/api/v1/accounts/features"
        async let web = client.get([PageFeature].self, path: path)
        async let ios = client.get([PageFeature].self, path: path, query: ["platform": "IOS"])
        return try await web.filter { !$0.isWebsiteLink } + ios.filter(\.isWebsiteLink)
    }
}

/// Everything on, for the demo data switch and the UI tests.
public struct DemoFeaturesService: FeaturesServicing {
    public init() {}
    public func features() async throws -> [PageFeature] { [] }
}

/// Which pages are on. A page counts as on until the list says otherwise, so a slow or failed load never hides the app (the
/// service enforces nothing; it only hides pages, as on the web).
@MainActor @Observable
public final class PageSwitches {
    public private(set) var features: [PageFeature]?
    private var loadedAt: Date?
    private let freshFor: TimeInterval = 30

    public init(features: [PageFeature]? = nil) {
        self.features = features
    }

    /// True unless the page is off, or every market it has is off.
    public func isOn(_ key: String) -> Bool {
        features?.first { $0.key == key }?.isOpen ?? true
    }

    /// The links whose website the admin left on for this role.
    public func allowed(_ links: [ResearchLink]) -> [ResearchLink] {
        links.filter { link in link.switchKey.map { isOn($0) } ?? true }
    }

    /// True when at least one of the keys is on.
    public func isAnyOn(_ keys: [String]) -> Bool { keys.contains(where: isOn) }

    /// True unless the page or this market ("US" or "INDIA") of the page is off.
    public func isOn(_ key: String, market: String) -> Bool {
        guard let feature = features?.first(where: { $0.key == key }) else { return true }
        return feature.isEnabled && feature.marketOn(market)
    }

    /// The markets of a page the admin left on for this role, in the usual order (US, India).
    public func markets<Market: CaseIterable & RawRepresentable>(for key: String, of type: Market.Type = Market.self) -> [Market]
    where Market.RawValue == String {
        Market.allCases.filter { isOn(key, market: $0.rawValue) }
    }

    /// The markets whose watchlist page is on (the web has one page key for each: `watchlist-us` and `watchlist-india`).
    public func watchlistMarkets() -> [WatchlistMarket] {
        WatchlistMarket.allCases.filter { isOn($0 == .us ? "watchlist-us" : "watchlist-india") }
    }

    /// Asks again unless the list is under 30 seconds old; a failure keeps the list there is.
    public func refresh(using service: (any FeaturesServicing)?, force: Bool = false) async {
        guard let service else { return }
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < freshFor { return }
        do {
            features = try await service.features()
            loadedAt = Date()
        } catch {
            return
        }
    }

    /// Forgets the list (at sign out), so the next person starts with every page on until theirs arrives.
    public func reset() {
        features = nil
        loadedAt = nil
    }
}

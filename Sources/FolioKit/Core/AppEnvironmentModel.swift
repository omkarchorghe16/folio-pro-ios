import Foundation
import Observation

/// The selected environment and what is built from it. Screens read it; changing a setting bumps `revision`, which
/// the app uses to rebuild the screens that hold data from the old address.
@MainActor @Observable
public final class AppEnvironmentModel {
    public var settings: EnvironmentSettings {
        didSet {
            guard settings != oldValue else { return }
            store.save(settings)
            offline.reset()
            revision += 1
        }
    }
    public private(set) var revision = 0
    public let offline: OfflineStatus
    private let cache: ResponseCache?

    private let store: any SettingsStoring
    private let transport: any HTTPTransport

    /// `defaultDevHost` is used on the first launch, before the user has saved anything (the app passes the value of
    /// `FOLIO_DEV_HOST` from the build settings).
    public init(
        store: any SettingsStoring = UserDefaultsSettingsStore(), transport: any HTTPTransport = URLSessionTransport(),
        defaultDevHost: String = "localhost:8090", cache: ResponseCache? = nil
    ) {
        let offline = OfflineStatus()
        self.offline = offline
        self.store = store
        self.cache = cache
        self.transport = cache.map { CachingTransport(base: transport, cache: $0, status: offline) } ?? transport
        self.settings = store.load() ?? EnvironmentSettings(devHost: defaultDevHost)
    }

    /// Removes the answers kept for offline use.
    public func clearSavedData() {
        cache?.clear()
        offline.reset()
    }

    /// A client for the selected environment, or nil when its address is missing or invalid.
    public var client: APIClient? {
        settings.baseURL.map { APIClient(baseURL: $0, transport: transport) }
    }

    /// The sectors service for the selected environment (demo data when switched on), or nil without an address.
    public func makeSectorsService() -> (any SectorsServicing)? {
        if settings.useDemoData { return DemoSectorsService() }
        return client.map { SectorsService(client: $0) }
    }

    public func makeWatchlistsService() -> (any WatchlistsServicing)? {
        if settings.useDemoData { return DemoWatchlistsService() }
        return client.map { WatchlistsService(client: $0) }
    }

    public func makePortfolioService() -> (any PortfolioServicing)? {
        if settings.useDemoData { return DemoPortfolioService() }
        return client.map { PortfolioService(client: $0) }
    }

    public func makeSymbolSearchService() -> (any SymbolSearchServicing)? {
        if settings.useDemoData { return DemoSymbolSearchService() }
        return client.map { SymbolSearchService(client: $0) }
    }

    public func makeAnalysisService() -> (any AnalysisServicing)? {
        if settings.useDemoData { return DemoAnalysisService() }
        return client.map { AnalysisService(client: $0) }
    }

    public func makeScreenerService() -> (any ScreenerServicing)? {
        if settings.useDemoData { return DemoScreenerService() }
        return client.map { ScreenerService(client: $0) }
    }

    public func makeEtfCatalogService() -> (any EtfCatalogServicing)? {
        if settings.useDemoData { return DemoEtfCatalogService() }
        return client.map { EtfCatalogService(client: $0) }
    }

    public func makeCryptoCatalogService() -> (any CryptoCatalogServicing)? {
        if settings.useDemoData { return DemoCryptoCatalogService() }
        return client.map { CryptoCatalogService(client: $0) }
    }

    public func makeMutualFundService() -> (any MutualFundServicing)? {
        if settings.useDemoData { return DemoMutualFundService() }
        return client.map { MutualFundService(client: $0) }
    }

    public func makeIpoService() -> (any IpoServicing)? {
        if settings.useDemoData { return DemoIpoService() }
        return client.map { IpoService(client: $0) }
    }

    public func makeAdminService() -> (any AdminServicing)? {
        if settings.useDemoData { return DemoAdminService() }
        return client.map { AdminService(client: $0) }
    }

    public func makeStockDataService() -> (any StockDataServicing)? {
        if settings.useDemoData { return DemoStockDataService() }
        return client.map { StockDataService(client: $0) }
    }

    public func makeMarketDataService() -> (any MarketDataServicing)? {
        if settings.useDemoData { return DemoMarketDataService() }
        return client.map { MarketDataService(client: $0) }
    }

    /// Asks the backend's health check; returns "ok" or throws the reason.
    public func checkConnection() async throws -> String {
        guard let client else { throw APIError.invalidURL(settings.selected.title) }
        return try await client.getText(path: "/healthz")
    }
}

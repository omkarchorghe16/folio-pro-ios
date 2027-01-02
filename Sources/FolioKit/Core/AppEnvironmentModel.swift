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
            // The figures of another server, or none in demo mode: the Portfolio screen writes them anew.
            widget.clear()
            favorites.reset()
            revision += 1
        }
    }
    public private(set) var revision = 0
    public let offline: OfflineStatus
    /// Who is signed in; its access token goes on every portfolio and accounts call.
    public let session: SessionModel
    /// Which pages the admin switched on for the signed-in person's role.
    public let switches = PageSwitches()
    /// The stars of stocks, the same in every screen.
    public let favorites = StockFavorites()
    /// Everything that is saved on the phone at once, for days without the server.
    public let offlineDownload: OfflineDownloadModel
    /// The figures of the Home Screen widget.
    public let widget: PortfolioWidgetModel
    private let cache: ResponseCache?
    private let reachability = ServerReachability()
    /// Reads from the server only and keeps every answer.
    private let savingTransport: (any HTTPTransport)?

    private let demoOwnFunds = DemoOwnFundsService()
    private let store: any SettingsStoring
    private let transport: any HTTPTransport

    /// `defaultDevHost` is used on the first launch, before the user has saved anything (the app passes the value of
    /// `FOLIO_DEV_HOST` from the build settings).
    public init(
        store: any SettingsStoring = UserDefaultsSettingsStore(), transport: any HTTPTransport = URLSessionTransport(),
        defaultDevHost: String = "localhost:8090", cache: ResponseCache? = nil,
        sessionStore: any SessionStoring = InMemorySessionStore(), downloads: any OfflineDownloadStoring = InMemoryOfflineDownloadStore(),
        widget: PortfolioWidgetModel? = nil
    ) {
        self.widget = widget ?? PortfolioWidgetModel()
        let offline = OfflineStatus()
        self.offline = offline
        self.store = store
        self.cache = cache
        let settings = store.load() ?? EnvironmentSettings(devHost: defaultDevHost)
        self.settings = settings
        // Sign in, refresh and sign out use the plain transport: they carry no token and must never come from a saved copy.
        let session = SessionModel(store: sessionStore, makeCalls: { [store] in
            (store.load() ?? settings).baseURL.map { AuthCalls(client: APIClient(baseURL: $0, transport: transport)) }
        })
        self.session = session
        let authorized = AuthorizingTransport(base: transport, tokens: session)
        let reachability = reachability
        self.transport = cache.map { CachingTransport(base: authorized, cache: $0, status: offline, reachability: reachability) } ?? authorized
        savingTransport = cache.map { CachingTransport(base: authorized, cache: $0, status: offline, reachability: reachability, mode: .storeOnly) }
        offlineDownload = OfflineDownloadModel(store: downloads)
        session.onEnded = { [weak self] in self?.clearSavedData(); self?.switches.reset(); self?.revision += 1 }
    }

    /// Removes the answers kept for offline use.
    public func clearSavedData() {
        cache?.clear()
        offlineDownload.forget()
        widget.clear()
        favorites.reset()
        offline.reset()
    }

    /// The room the saved answers take on the phone.
    public var savedDataSize: Int { cache?.sizeInBytes() ?? 0 }

    /// The reads of every screen, for "Save for offline"; nil in demo mode, without an address and before sign in.
    public func makeOfflineReads() -> OfflineReads? {
        guard !settings.useDemoData, session.isSignedIn, let url = settings.baseURL, let savingTransport else { return nil }
        return OfflineReads(client: APIClient(baseURL: url, transport: savingTransport), userID: session.userID, isAdmin: session.isAdmin,
                            switches: switches)
    }

    /// Asks the server again after it was away; when it answers, the screens load anew. False while it is still away.
    public func reconnect() async -> Bool {
        reachability.reset()
        guard (try? await Deadline.first(within: CachingTransport.quoteLook, { [client] in try await client?.getText(path: "/healthz") })) != nil
        else { return false }
        offline.reset()
        revision += 1
        return true
    }

    /// The accounts service (registration, recovery, password and email), or nil without an address. It sends the access token
    /// of the signed-in person; registration and recovery need none.
    public func makeAccountsService() -> (any AccountsServicing)? {
        client.map { AccountsService(client: $0) }
    }

    /// A client for the selected environment, or nil when its address is missing or invalid.
    public var client: APIClient? {
        settings.baseURL.map { APIClient(baseURL: $0, transport: transport) }
    }

    /// The sectors service for the selected environment (demo data when switched on), or nil without an address.
    public func makeSectorsService() -> (any SectorsServicing)? {
        if settings.useDemoData { return DemoSectorsService() }
        return client.map { SectorsService(client: $0, userID: session.userID) }
    }

    public func makeWatchlistsService() -> (any WatchlistsServicing)? {
        if settings.useDemoData { return DemoWatchlistsService() }
        return client.map { WatchlistsService(client: $0, userID: session.userID) }
    }

    public func makePortfolioService() -> (any PortfolioServicing)? {
        if settings.useDemoData { return DemoPortfolioService() }
        return client.map { PortfolioService(client: $0, userID: session.userID) }
    }

    /// Where the targets, limits and picked sizes of the Portfolio page are kept.
    public func makePortfolioPlanStore() -> any PortfolioPlanStoring {
        settings.useDemoData ? InMemoryPortfolioPlanStore() : UserDefaultsPortfolioPlanStore(userID: session.userID)
    }

    public func makeSymbolSearchService() -> (any SymbolSearchServicing)? {
        if settings.useDemoData { return DemoSymbolSearchService() }
        return client.map { SymbolSearchService(client: $0) }
    }

    public func makeAnalysisService() -> (any AnalysisServicing)? {
        if settings.useDemoData { return DemoAnalysisService() }
        return client.map { AnalysisService(client: $0) }
    }

    public func makeOverviewService() -> (any OverviewServicing)? {
        if settings.useDemoData { return DemoOverviewService() }
        return client.map { OverviewService(client: $0) }
    }

    public func makeScreenerService() -> (any ScreenerServicing)? {
        if settings.useDemoData { return DemoScreenerService() }
        return client.map { ScreenerService(client: $0) }
    }

    public func makeEtfCatalogService() -> (any EtfCatalogServicing)? {
        if settings.useDemoData { return DemoEtfCatalogService() }
        return client.map { EtfCatalogService(client: $0, userID: session.userID) }
    }

    public func makeCryptoCatalogService() -> (any CryptoCatalogServicing)? {
        if settings.useDemoData { return DemoCryptoCatalogService() }
        return client.map { CryptoCatalogService(client: $0, userID: session.userID) }
    }

    public func makeMutualFundService() -> (any MutualFundServicing)? {
        if settings.useDemoData { return DemoMutualFundService() }
        return client.map { MutualFundService(client: $0, userID: session.userID) }
    }

    /// What the person bought and sold in mutual funds. The demo one is shared, so that a purchase made on a fund's page shows
    /// under Portfolio.
    public func makeOwnFundsService() -> (any OwnFundsServicing)? {
        if settings.useDemoData { return demoOwnFunds }
        return client.map { OwnFundsService(client: $0, userID: session.userID) }
    }

    /// Nil without an address.
    public func makeOwnFundsModel() -> OwnFundsModel? {
        guard let service = makeOwnFundsService(), let catalog = makeMutualFundService() else { return nil }
        return OwnFundsModel(service: service, catalog: catalog)
    }

    public func makeIpoService() -> (any IpoServicing)? {
        if settings.useDemoData { return DemoIpoService() }
        return client.map { IpoService(client: $0, userID: session.userID) }
    }

    public func makeAIProvidersService() -> (any AIProvidersServicing)? {
        if settings.useDemoData { return DemoAIProvidersService() }
        return client.map { AIProvidersService(client: $0) }
    }

    public func makeAdminOperationsService() -> (any AdminOperationsServicing)? {
        if settings.useDemoData { return DemoAdminOperationsService() }
        return client.map { AdminOperationsService(client: $0) }
    }

    public func makeNotesService() -> (any NotesServicing)? {
        if settings.useDemoData { return DemoNotesService() }
        return client.map { NotesService(client: $0) }
    }

    public func makeHoldingSectorFinder() -> (any HoldingSectorFinding)? {
        if settings.useDemoData { return DemoHoldingSectorFinder() }
        return client.map { HoldingSectorFinder(client: $0, userID: session.userID) }
    }

    public func makeAdminService() -> (any AdminServicing)? {
        if settings.useDemoData { return DemoAdminService() }
        return client.map { AdminService(client: $0) }
    }

    public func makeProfileService() -> (any ProfileServicing)? {
        if settings.useDemoData { return DemoProfileService() }
        return client.map { ProfileService(client: $0) }
    }

    public func makePreferencesService() -> (any PreferencesServicing)? {
        if settings.useDemoData { return DemoPreferencesService() }
        return client.map { PreferencesService(client: $0) }
    }

    /// The company details (read by everyone, saved by the admin).
    public func makeSiteService() -> (any SiteServicing)? {
        if settings.useDemoData { return DemoSiteService() }
        return client.map { SiteService(client: $0) }
    }

    public func makeFeaturesService() -> (any FeaturesServicing)? {
        if settings.useDemoData { return DemoFeaturesService() }
        return client.map { FeaturesService(client: $0) }
    }

    public func makeAdminAccountsService() -> (any AdminAccountsServicing)? {
        if settings.useDemoData { return DemoAdminAccountsService() }
        return client.map { AdminAccountsService(client: $0) }
    }

    public func makeImportService() -> (any ImportServicing)? {
        if settings.useDemoData { return DemoImportService() }
        return client.map { ImportService(client: $0, userID: session.userID) }
    }

    public func makeColumnPreferencesService() -> (any ColumnPreferencesServicing)? {
        if settings.useDemoData { return DemoColumnPreferencesService() }
        return client.map { ColumnPreferencesService(client: $0, userID: session.userID) }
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

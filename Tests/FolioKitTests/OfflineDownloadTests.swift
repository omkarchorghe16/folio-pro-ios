import Foundation
import Testing
@testable import FolioKit

@MainActor
struct OfflineDownloadTests {
    private let cache = ResponseCache(directory: URL.temporaryDirectory.appending(path: UUID().uuidString))
    private let store = InMemoryOfflineDownloadStore()

    private static let answers: [String: String] = [
        "/healthz": "ok",
        "/api/v1/accounts/features": "[]",
        "/api/v1/users/1/portfolio-entries/US/summary": "{}",
        "/api/v1/users/1/stock-holdings/US": #"[{"id":1,"currency":"USD","symbol":"AAA","name":"Alpha","assetType":"STOCK","averageCost":1}]"#,
        "/api/v1/users/1/stock-holdings/India": "[]",
        "/api/v1/watchlists": #"[{"id":1,"name":"Core","market":"US","currency":"USD","isFavorite":false,"items":[{"id":1,"symbol":"AAA","name":"Alpha","isFavorite":false}]}]"#,
        "/api/market/us": #"{"rows":[{"symbol":"AAA","price":{"value":10}}],"refreshing":[]}"#,
        "/api/stocks/us/analysis": #"{"analyses":[],"pending":[],"failures":[]}"#,
        "/api/stocks/india/analysis": #"{"analyses":[],"pending":[],"failures":[]}"#,
        "/api/v1/notes": #"[{"id":1,"kind":"NOTE","title":"T","body":"B","done":false}]"#,
        "/api/jobs": "[]",
    ]

    private func transport(_ answers: [String: String] = Self.answers) -> StubTransport {
        StubTransport(byPath: answers.mapValues { .init(body: Data($0.utf8)) })
    }

    private func reads(_ transport: any HTTPTransport, isAdmin: Bool = true) -> OfflineReads {
        let caching = CachingTransport(base: transport, cache: cache, status: OfflineStatus(), mode: .storeOnly)
        return OfflineReads(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: caching), userID: 1,
                            isAdmin: isAdmin, switches: PageSwitches())
    }

    @Test func everythingIsReadOnlyAndCanBeReadWithoutTheServer() async throws {
        defer { cache.clear() }
        let transport = transport()
        let model = OfflineDownloadModel(store: store)
        await model.run(reads(transport))
        #expect(model.savedAt != nil && store.savedAt() != nil && !model.isRunning && model.doneParts == model.allParts)
        #expect(model.message?.contains("Not everything") == true, "the stub has no answer for some pages")
        let written = transport.requests.filter { $0.httpMethod != "GET" && $0.url?.path.hasPrefix("/api/market/") != true }
        #expect(written.isEmpty, "saving for offline changes nothing and asks no AI")

        // The screens' own services find the copies.
        let away = StubTransport([.init(error: URLError(.cannotConnectToHost))])
        let client = APIClient(baseURL: URL(string: "http://mac.local:8090")!,
                               transport: CachingTransport(base: away, cache: cache, status: OfflineStatus()))
        let lists = WatchlistsViewModel(service: WatchlistsService(client: client, userID: 1), marketData: MarketDataService(client: client))
        await lists.load()
        await lists.waitForPrices()
        #expect(lists.lists.map(\.name) == ["Core"] && lists.quotes["AAA"]?.price == 10)
        #expect(try await PortfolioService(client: client, userID: 1).holdings(market: .us).count == 1)
        #expect(try await NotesService(client: client).notes().count == 1)
        let analysis = AnalysisViewModel(subject: .stock(StockRef(market: .us, symbol: "AAA", name: "Alpha")), service: AnalysisService(client: client))
        await analysis.load()
        #expect(analysis.state == .loaded)
        #expect(away.requests.count == 1, "the first read finds the server away; the others do not wait for it")
    }

    @Test func onlyAnAdminSavesTheAdminLists() {
        #expect(reads(transport()).steps.contains { $0.title == "Admin" })
        #expect(!reads(transport(), isAdmin: false).steps.contains { $0.title == "Admin" })
    }

    @Test func withoutAServerItStopsAtOnceAndKeepsTheOldDate() async {
        let old = Date(timeIntervalSince1970: 1000)
        let store = InMemoryOfflineDownloadStore(savedAt: old)
        let model = OfflineDownloadModel(store: store)
        let away = StubTransport([.init(error: URLError(.cannotConnectToHost))])
        await model.run(reads(away))
        #expect(model.savedAt == old && model.message?.contains("cannot be reached") == true && away.requests.count < 10)

        let off = OfflineDownloadModel(store: store)
        await off.run(reads(StubTransport([.init(status: 502)])))
        #expect(off.savedAt == old && off.message?.contains("do not answer") == true)
    }

    @Test func itRunsByItselfOnceADayUnlessSwitchedOff() async {
        defer { cache.clear() }
        let now = Date()
        let fresh = OfflineDownloadModel(store: InMemoryOfflineDownloadStore(savedAt: now.addingTimeInterval(-3600)))
        let transport = transport()
        await fresh.runIfDue(reads(transport), now: now)
        #expect(transport.requests.isEmpty)
        let off = OfflineDownloadModel(store: InMemoryOfflineDownloadStore(automatic: false))
        await off.runIfDue(reads(transport), now: now)
        #expect(transport.requests.isEmpty)
        let due = OfflineDownloadModel(store: InMemoryOfflineDownloadStore(savedAt: now.addingTimeInterval(-90_000)))
        await due.runIfDue(reads(transport), now: now)
        #expect(!transport.requests.isEmpty)
        due.forget()
        #expect(due.savedAt == nil)
        due.isAutomatic = false
        await due.run(nil)
        #expect(!due.isRunning)
    }

    @Test func theAppOffersItOnlyAfterSignInAndConnectsAgain() async {
        defer { cache.clear() }
        let session = InMemorySessionStore()
        session.save(AuthSession(accessToken: "t", refreshToken: "r", expiresAt: .distantFuture, role: .admin, accountId: nil))
        let app = AppEnvironmentModel(store: MemorySettingsStore(), transport: transport(), cache: cache, sessionStore: session, downloads: store)
        let reads = app.makeOfflineReads()
        #expect(reads != nil)
        await app.offlineDownload.run(reads)
        #expect(app.savedDataSize > 0)
        let before = app.revision
        #expect(await app.reconnect() && app.revision == before + 1)
        app.clearSavedData()
        #expect(app.savedDataSize == 0 && app.offlineDownload.savedAt == nil)

        let signedOut = AppEnvironmentModel(store: MemorySettingsStore(), transport: StubTransport([.init(error: URLError(.timedOut))]), cache: cache)
        #expect(signedOut.makeOfflineReads() == nil)
        #expect(await signedOut.reconnect() == false)
    }
}

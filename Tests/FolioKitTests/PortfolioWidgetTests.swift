import Foundation
import Testing
@testable import FolioKit

struct DayChangeTests {
    private func row(_ id: Int, quantity: Double?, price: Double?, percent: Double?) -> HoldingRow {
        HoldingRow(holding: StockHolding(id: id, currency: "USD", symbol: "S\(id)", name: "S\(id)", quantity: quantity, averageCost: 1),
                   quote: Quote(symbol: "S\(id)", price: price, changePercent: percent))
    }

    @Test func addsUpTheMovesSinceThePreviousClose() throws {
        // 10 x 110 was 1,000 and 5 x 90 was 500: 1,550 now against 1,500.
        let day = try #require(DayChange(rows: [row(1, quantity: 10, price: 110, percent: 10), row(2, quantity: 5, price: 90, percent: -10)]))
        #expect(abs(day.amount - 50) < 0.0001)
        #expect(abs(day.percent - 3.3333) < 0.001)
    }

    @Test func leavesOutHoldingsWithoutAQuantityPriceOrPercent() {
        let incomplete = [row(1, quantity: nil, price: 10, percent: 1), row(2, quantity: 1, price: nil, percent: 1),
                          row(3, quantity: 1, price: 10, percent: nil), row(4, quantity: 1, price: 0, percent: -100)]
        #expect(DayChange(rows: incomplete) == nil)
        #expect(DayChange(rows: incomplete + [row(5, quantity: 1, price: 101, percent: 1)])?.percent.rounded() == 1)
    }
}

struct PortfolioSnapshotStoreTests {
    @Test func theFileComesBackAndCanBeRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FilePortfolioSnapshotStore(folder: folder)
        #expect(store.load() == nil)
        let snapshot = PortfolioSnapshot.sample(at: Date(timeIntervalSinceReferenceDate: 1_000))
        store.save(snapshot)
        #expect(store.load() == snapshot)
        store.save(nil)
        #expect(store.load() == nil)
    }

    @Test func theTimeIsThatOfTheOldestFigures() {
        let old = Date(timeIntervalSinceReferenceDate: 1), new = Date(timeIntervalSinceReferenceDate: 2)
        var snapshot = PortfolioSnapshot.sample(at: new)
        snapshot.markets[1] = .init(market: .india, currency: "INR", value: 1, dayChange: nil, dayChangePercent: nil, asOf: old)
        #expect(snapshot.asOf == old)
    }
}

@MainActor
struct PortfolioWidgetModelTests {
    private func loaded(_ market: WatchlistMarket = .us) async -> PortfolioViewModel {
        let model = PortfolioViewModel(service: DemoPortfolioService(), marketData: DemoMarketDataService(), market: market, repollDelay: .zero)
        await model.load()
        await model.waitForPrices()
        return model
    }

    @Test func showsTheTotalOfThePortfolioScreen() async throws {
        let store = InMemoryPortfolioSnapshotStore()
        var reloads = 0
        let widget = PortfolioWidgetModel(store: store) { reloads += 1 }
        widget.setAmountsHidden(false)
        let us = await loaded(), india = await loaded(.india)
        widget.update(from: [india, us], savedAt: nil)

        let snapshot = try #require(store.load())
        #expect(snapshot.markets.map(\.market) == [.us, .india] && !snapshot.amountsHidden)
        #expect(snapshot.markets[0].value == us.valuation?.summary.totals?.currentValue)
        #expect(snapshot.markets[0].dayChangePercent != nil && snapshot.markets[0].asOf == us.pricedAt)
        let before = reloads
        widget.update(from: [india, us], savedAt: nil)
        #expect(reloads == before, "nothing new, so the widget is not drawn again")
    }

    @Test func hiddenOrUnknownChoiceWritesNoAmount() async throws {
        let store = InMemoryPortfolioSnapshotStore()
        let widget = PortfolioWidgetModel(store: store)
        let us = await loaded()
        widget.update(from: [us], savedAt: nil)
        var market = try #require(store.load()?.markets.first)
        #expect(market.value == nil && market.dayChange == nil && market.dayChangePercent != nil, "the choice is not known yet")

        widget.setAmountsHidden(false)
        widget.update(from: [us], savedAt: nil)
        market = try #require(store.load()?.markets.first)
        #expect(market.value != nil)

        widget.setAmountsHidden(true)
        market = try #require(store.load()?.markets.first)
        #expect(market.value == nil && store.load()?.amountsHidden == true, "removed at once, not at the next load")
    }

    @Test func aFailedMarketKeepsItsFiguresAndAnOfflineCopyItsTime() async throws {
        let copy = Date(timeIntervalSinceReferenceDate: 5)
        let store = InMemoryPortfolioSnapshotStore(PortfolioSnapshot.sample(at: Date(timeIntervalSinceReferenceDate: 9)))
        let widget = PortfolioWidgetModel(store: store)
        let us = await loaded()
        let notLoaded = PortfolioViewModel(service: DemoPortfolioService(), market: .india)
        widget.update(from: [us, notLoaded], savedAt: copy)
        let markets = try #require(store.load()?.markets)
        #expect(markets.count == 2 && markets[0].asOf == copy)
        #expect(markets[1].value == 250_000)
    }

    @Test func theTriggerFollowsPricesAndTheChoice() async {
        let widget = PortfolioWidgetModel()
        let us = PortfolioViewModel(service: DemoPortfolioService(), marketData: DemoMarketDataService(), repollDelay: .zero)
        let start = PortfolioWidgetTrigger(models: [us], widget: widget)
        await us.load()
        await us.waitForPrices()
        let priced = PortfolioWidgetTrigger(models: [us], widget: widget)
        #expect(priced != start)
        widget.setAmountsHidden(true)
        #expect(PortfolioWidgetTrigger(models: [us], widget: widget) != priced)
    }

    @Test func removingTheSavedDataEmptiesTheWidget() {
        let store = InMemoryPortfolioSnapshotStore(.sample(at: .now))
        var reloads = 0
        let app = AppEnvironmentModel(store: InMemoryWidgetSettings(), widget: PortfolioWidgetModel(store: store) { reloads += 1 })
        app.clearSavedData()
        #expect(store.load() == nil && reloads == 1 && app.widget.amountsHidden == nil)
        app.clearSavedData()
        #expect(reloads == 1)

        store.save(.sample(at: .now))
        app.settings.devHost = "other.local:8090"
        #expect(store.load() == nil, "another server's figures go too")
    }
}

private final class InMemoryWidgetSettings: SettingsStoring, @unchecked Sendable {
    func load() -> EnvironmentSettings? { nil }
    func save(_ settings: EnvironmentSettings) {}
}

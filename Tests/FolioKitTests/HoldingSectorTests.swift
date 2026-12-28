import Foundation
import Testing
@testable import FolioKit

@MainActor
struct HoldingSectorTests {
    private func finder(_ answers: [String: String]) -> HoldingSectorFinder {
        HoldingSectorFinder(client: APIClient(baseURL: URL(string: "http://mac.local:8090")!,
                                              transport: StubTransport(byPath: answers.mapValues { .init(body: Data($0.utf8)) })), userID: 1)
    }
    private let market = #"{"rows":[{"symbol":"AAA","sector":{"value":"Technology"},"industry":{"value":"Chips"}}],"refreshing":[]}"#

    @Test func aUSStockHasItsSectorOrWithSeveralListsItsIndustryFirst() async throws {
        let one = finder(["/api/stocks": #"[{"id":2,"sectorName":"AI"},{"id":1,"sectorName":"TOP"}]"#, "/api/market/us": market])
        #expect(try await one.sectors(of: SymbolMatch(symbol: "AAA", name: "A"), market: .us) == ["Technology", "AI"])
        let two = finder(["/api/stocks": #"[{"id":2,"sectorName":"AI"},{"id":1,"sectorName":"Chips"}]"#, "/api/market/us": market])
        #expect(try await two.sectors(of: SymbolMatch(symbol: "AAA", name: "A"), market: .us) == ["Chips", "AI"])
        let etf = finder(["/api/stocks": "[]", "/api/research/sectors": #"[{"id":1,"name":"ETF","builtIn":true,"savedProviders":[]}]"#])
        #expect(try await etf.sectors(of: SymbolMatch(symbol: "E", name: "E", assetType: "ETF"), market: .us) == ["ETF"])
    }

    @Test func anIndianStockHasTheWatchlistsThatHoldIt() async throws {
        let lists = #"[{"id":5,"name":"Defence","market":"India","currency":"INR","isFavorite":false,"items":[{"id":1,"symbol":"AAA.NS","name":"A","isFavorite":false}]}]"#
        #expect(try await finder(["/api/v1/watchlists": lists]).sectors(of: SymbolMatch(symbol: "AAA", name: "A"), market: .india) == ["Defence"])
    }

    @Test func theFormFillsInTheSectorUnlessOneWasPicked() async {
        struct Finder: HoldingSectorFinding {
            var answer: [String]?
            func sectors(of match: SymbolMatch, market: WatchlistMarket) async throws -> [String] {
                guard let answer else { throw URLError(.timedOut) }
                return answer
            }
        }
        func form(_ finder: Finder) -> HoldingFormModel {
            HoldingFormModel(service: DemoPortfolioService(), symbols: DemoSymbolSearchService(), sectors: DemoSectorsService(), finder: finder,
                             market: .us, preset: SymbolMatch(symbol: "AAA", name: "A"), decimalSeparator: ".")
        }
        let model = form(Finder(answer: ["Chips", "AI"]))
        await model.suggestSector()
        #expect(model.sector == "Chips" && model.sectorChoices == ["Chips", "AI"] && model.sectorNote == nil && !model.isFindingSector)
        model.sector = "AI"
        await model.suggestSector()
        #expect(model.sector == "AI", "the person's own choice stays")
        model.choose(nil)
        #expect(model.sector.isEmpty && model.sectorChoices.isEmpty)
        let none = form(Finder(answer: []))
        await none.suggestSector()
        #expect(none.sectorNote?.hasPrefix("No sector is saved") == true && none.sector.isEmpty)
        let failed = form(Finder(answer: nil))
        await failed.suggestSector()
        #expect(failed.sectorNote?.contains("could not be looked up") == true)
    }

    @Test func theScreenerStartsWithTheLastFilters() async {
        final class Store: ScreenerFilterStoring, @unchecked Sendable {
            var saved: Data?
            func load() -> ScreenerFilters? { saved.flatMap { try? JSONDecoder().decode(ScreenerFilters.self, from: $0) } }
            func save(_ filters: ScreenerFilters) { saved = try? JSONEncoder().encode(filters) }
        }
        let store = Store()
        let first = ScreenerViewModel(service: DemoScreenerService(), store: store)
        await first.load()
        let sector = first.sectors.first?.name ?? ""
        await first.setSector(sector)
        await first.setChoice("Under 15", for: .peRatio)
        let second = ScreenerViewModel(service: DemoScreenerService(), store: store)
        #expect(!sector.isEmpty && second.filters == first.filters && second.filters.peRatio == "Under 15")
        await second.load()
        #expect(second.industries == first.industries)
    }
}

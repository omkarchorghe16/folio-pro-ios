import Foundation
import Testing
@testable import FolioKit

struct SectorsServiceTests {
    private let base = URL(string: "http://mac.local:8090")!

    private func service(replying body: Data, status: Int = 200) -> (SectorsService, StubTransport) {
        let transport = StubTransport([.init(status: status, body: body)])
        return (SectorsService(client: APIClient(baseURL: base, transport: transport)), transport)
    }

    @Test func listsSectorsFromARealTrimmedAnswer() async throws {
        let (service, transport) = service(replying: try Fixture.data("sectors-us"))
        let sectors = try await service.listSectors(market: .us)

        #expect(sectors.count == 4)
        #expect(sectors[0].name == "Aerospace & Defence")
        #expect(sectors[0].savedProviders == ["GEMINI"])
        #expect(sectors[0].lastGeneratedAt != nil)
        #expect(sectors[1].lastGeneratedAt == nil)
        #expect(transport.requests.first?.url?.absoluteString == "http://mac.local:8090/api/research/sectors?market=US")
    }

    @Test func indiaUsesTheUpperCaseMarketForSectorsAndLowerCaseInThePortfolioPaths() async throws {
        let (service, transport) = service(replying: try Fixture.data("favorite-sectors-us"))
        _ = try await service.favoriteSectorIDs(market: .india)
        _ = try? await service.listSectors(market: .india)
        let urls = transport.requests.compactMap(\.url?.absoluteString)
        #expect(urls[0] == "http://mac.local:8090/api/v1/users/1/favorite-sectors/india")
        #expect(urls[1] == "http://mac.local:8090/api/research/sectors?market=INDIA")
    }

    @Test func readsFavoritesAndOrder() async throws {
        let (favorites, _) = service(replying: try Fixture.data("favorite-sectors-us"))
        #expect(try await favorites.favoriteSectorIDs(market: .us) == [1, 3])

        let (order, transport) = service(replying: try Fixture.data("sector-order-us"))
        #expect(try await order.sectorOrder(market: .us) == [4, 2, 1, 3])
        #expect(transport.requests.first?.url?.path == "/api/v1/users/1/sector-order/us")
    }

    @Test func savingAStarPutsTheFlagForOneSector() async throws {
        let (service, transport) = service(replying: Data(), status: 204)
        try await service.setFavorite(market: .us, sectorID: 7, isFavorite: true)

        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "PUT")
        #expect(request.url?.path == "/api/v1/users/1/favorite-sectors/us/7")
        #expect(String(decoding: request.httpBody ?? Data(), as: UTF8.self) == #"{"isFavorite":true}"#)
    }
}

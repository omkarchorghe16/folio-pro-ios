import Foundation
import Testing
@testable import FolioKit

@MainActor
struct SectorsViewModelTests {
    private func makeService() -> FakeSectorsService {
        let service = FakeSectorsService()
        service.sectors = DemoSectorsService.sectors
        service.favorites = [1]
        service.order = [4, 3, 2, 1]
        return service
    }

    @Test func loadsTheListWithFavoritesFirst() async {
        let model = SectorsViewModel(service: makeService())
        #expect(model.state == .idle)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.arranged.map(\.id) == [1, 4, 3, 2])
        #expect(!model.isEmpty)
    }

    @Test func anEmptyListIsReportedAsEmpty() async {
        let service = makeService()
        service.sectors = []
        let model = SectorsViewModel(service: service)
        await model.load()
        #expect(model.isEmpty)
    }

    @Test func aFailureShowsTheMessageAndALaterLoadRecovers() async {
        let service = makeService()
        service.listError = APIError.network("offline")
        let model = SectorsViewModel(service: service)
        await model.load()
        guard case let .failed(message) = model.state else { Issue.record("expected a failure"); return }
        #expect(message.contains("could not be reached"))

        service.listError = nil
        await model.load()
        #expect(model.state == .loaded)
    }

    @Test func aFailedRefreshKeepsWhatWasShown() async {
        let service = makeService()
        let model = SectorsViewModel(service: service)
        await model.load()
        service.listError = APIError.network("offline")
        await model.load()
        // The list stays; the failure is reported as the state so the screen can show a banner.
        #expect(model.sectors.count == 4)
        guard case .failed = model.state else { Issue.record("expected the failure to be reported"); return }
    }

    @Test func starringIsImmediateAndSaved() async {
        let service = makeService()
        let model = SectorsViewModel(service: service)
        await model.load()
        await model.toggleFavorite(DemoSectorsService.sectors[1])

        #expect(model.favoriteIDs == [1, 2])
        #expect(service.savedFavorites.map(\.id) == [2])
        #expect(service.savedFavorites.first?.isFavorite == true)
        #expect(model.actionError == nil)
    }

    @Test func aFailedSaveRestoresTheStarAndSaysSo() async {
        let service = makeService()
        let model = SectorsViewModel(service: service)
        await model.load()
        service.favoriteError = APIError.server(status: 500, message: nil, requestID: nil)
        await model.toggleFavorite(DemoSectorsService.sectors[0])

        #expect(model.favoriteIDs == [1])
        #expect(model.actionError?.hasPrefix("The star could not be saved.") == true)
        model.clearActionError()
        #expect(model.actionError == nil)
    }

    @Test func switchingMarketReloads() async {
        let model = SectorsViewModel(service: makeService())
        await model.load()
        await model.select(market: .india)
        #expect(model.market == .india)
        #expect(model.state == .loaded)
    }

    @Test func draggingSavesTheNewOrderAndAFailurePutsItBack() async {
        let service = makeService()
        let model = SectorsViewModel(service: service)
        await model.load()
        await model.move(from: [3], to: 1)
        #expect(model.arranged.map(\.id) == [1, 2, 4, 3])
        #expect(service.savedOrders == [[1, 2, 4, 3]])

        service.orderError = APIError.network("offline")
        await model.move(from: [0], to: 3)
        #expect(model.arranged.map(\.id) == [1, 2, 4, 3])
        #expect(model.actionError?.hasPrefix("The order could not be saved.") == true)
    }
}

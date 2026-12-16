import Foundation
import Testing
@testable import FolioKit

struct EnvironmentSettingsTests {
    @Test(arguments: [
        ("Omkars-MacBook-Pro.local:8090", "http://Omkars-MacBook-Pro.local:8090"),
        ("192.168.1.69:8090", "http://192.168.1.69:8090"),
        ("  http://localhost:8090/ ", "http://localhost:8090"),
        ("https://folio.example.com//", "https://folio.example.com"),
    ])
    func devAddressesAreNormalized(input: String, expected: String) {
        let settings = EnvironmentSettings(selected: .dev, devHost: input)
        #expect(settings.baseURL?.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "http://", "ftp://host", "://x"])
    func badDevAddressesGiveNoURL(input: String) {
        #expect(EnvironmentSettings(selected: .dev, devHost: input).baseURL == nil)
    }

    @Test func productionNeedsHTTPS() {
        #expect(EnvironmentSettings(selected: .production, productionAddress: "http://folio.example.com").baseURL == nil)
        #expect(EnvironmentSettings(selected: .production, productionAddress: "folio.example.com").baseURL?.absoluteString
                == "https://folio.example.com")
    }

    @Test func productionIsUnusableUntilAnAddressIsSet() {
        #expect(EnvironmentSettings(selected: .production).baseURL == nil)
    }

    @Test @MainActor func changingASettingSavesItAndBumpsTheRevision() {
        let store = MemorySettingsStore()
        let model = AppEnvironmentModel(store: store, defaultDevHost: "mac.local:8090")
        #expect(model.settings.devHost == "mac.local:8090")
        #expect(model.revision == 0)

        model.settings.selected = .production
        #expect(model.revision == 1)
        #expect(store.load()?.selected == .production)
        #expect(model.client == nil)
        #expect(model.makeSectorsService() == nil)
    }

    @Test @MainActor func savedSettingsWinOverTheDefaultHost() {
        let store = MemorySettingsStore(EnvironmentSettings(devHost: "saved.local:9000"))
        let model = AppEnvironmentModel(store: store, defaultDevHost: "mac.local:8090")
        #expect(model.settings.devHost == "saved.local:9000")
    }

    @Test @MainActor func demoDataNeedsNoAddress() {
        let model = AppEnvironmentModel(store: MemorySettingsStore(EnvironmentSettings(devHost: "", useDemoData: true)))
        #expect(model.client == nil)
        #expect(model.makeSectorsService() is DemoSectorsService)
    }
}

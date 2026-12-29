import FolioKit
import SwiftUI
import WidgetKit

@main
struct FolioProApp: App {
    @State private var environment = FolioProApp.makeEnvironment()
    @State private var lock = FolioProApp.makeLock()

    /// `-FolioDemo` (used by the UI tests) starts with built-in sample data and an in-memory settings store.
    private static func makeEnvironment() -> AppEnvironmentModel {
        var host = Bundle.main.object(forInfoDictionaryKey: "FolioDevHost") as? String ?? "localhost:8090"
        #if targetEnvironment(simulator)
        // The Simulator shares the Mac's network, and iOS refuses to resolve the Mac's `.local` name for the app (DNS
        // "PolicyDenied"), so it always uses localhost. A phone uses FOLIO_DEV_HOST.
        host = "localhost:8090"
        #endif
        guard ProcessInfo.processInfo.arguments.contains("-FolioDemo") else {
            let cache = ResponseCache()
            cache.adopt()
            let environment = AppEnvironmentModel(defaultDevHost: host, cache: cache, sessionStore: KeychainSessionStore(),
                                                  downloads: UserDefaultsOfflineDownloadStore(),
                                                  widget: PortfolioWidgetModel(store: FilePortfolioSnapshotStore()) {
                                                      WidgetCenter.shared.reloadAllTimelines()
                                                  })
            #if targetEnvironment(simulator)
            // An address saved by an earlier run with the `.local` name.
            if environment.settings.devHost.lowercased().contains(".local") {
                environment.settings.devHost = host
            }
            #endif
            return environment
        }
        return AppEnvironmentModel(store: DemoSettingsStore(), defaultDevHost: host)
    }

    /// Face ID to open the app is off in demo mode (UI tests), so nothing waits for a face.
    private static func makeLock() -> AppLock {
        ProcessInfo.processInfo.arguments.contains("-FolioDemo")
            ? AppLock(authenticator: DeviceAuthenticator(), setting: UserDefaultsLockSetting(defaults: UserDefaults(suiteName: "folio.demo.lock") ?? .standard))
            : AppLock()
    }

    var body: some Scene {
        WindowGroup {
            RootGate()
                .environment(environment)
                .environment(lock)
                .preferredColorScheme(.dark)
                .tint(Theme.primary)
        }
    }
}

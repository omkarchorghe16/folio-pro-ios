import FolioKit
import SwiftUI

@main
struct FolioProApp: App {
    @State private var environment = FolioProApp.makeEnvironment()

    /// `-FolioDemo` (used by the UI tests) starts with built-in sample data and an in-memory settings store.
    private static func makeEnvironment() -> AppEnvironmentModel {
        var host = Bundle.main.object(forInfoDictionaryKey: "FolioDevHost") as? String ?? "localhost:8090"
        #if targetEnvironment(simulator)
        // The Simulator shares the Mac's network, and iOS refuses to resolve the Mac's `.local` name for the app (DNS
        // "PolicyDenied"), so it always uses localhost. A phone uses FOLIO_DEV_HOST.
        host = "localhost:8090"
        #endif
        guard ProcessInfo.processInfo.arguments.contains("-FolioDemo") else {
            let environment = AppEnvironmentModel(defaultDevHost: host, cache: ResponseCache())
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

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(environment)
                .preferredColorScheme(.dark)
                .tint(Theme.primary)
        }
    }
}

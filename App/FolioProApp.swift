import FolioKit
import SwiftUI

@main
struct FolioProApp: App {
    @State private var environment = FolioProApp.makeEnvironment()

    /// `-FolioDemo` (used by the UI tests) starts with built-in sample data and an in-memory settings store.
    private static func makeEnvironment() -> AppEnvironmentModel {
        let host = Bundle.main.object(forInfoDictionaryKey: "FolioDevHost") as? String ?? "localhost:8090"
        guard ProcessInfo.processInfo.arguments.contains("-FolioDemo") else {
            return AppEnvironmentModel(defaultDevHost: host, cache: ResponseCache())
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

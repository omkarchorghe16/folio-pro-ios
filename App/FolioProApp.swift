import FolioKit
import SwiftUI

@main
struct FolioProApp: App {
    @State private var environment = AppEnvironmentModel(
        defaultDevHost: Bundle.main.object(forInfoDictionaryKey: "FolioDevHost") as? String ?? "localhost:8090")

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(environment)
                .preferredColorScheme(.dark)
                .tint(Theme.primary)
        }
    }
}

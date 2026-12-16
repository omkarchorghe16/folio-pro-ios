import FolioKit
import SwiftUI

/// Tools and settings: Admin (developer tools, shown to everyone until login exists), the backend environment, About.
struct MoreScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            List {
                Section("Tools") {
                    NavigationLink {
                        ComingSoonScreen(
                            title: "Admin",
                            detail: "Edit the AI prompts and run backend jobs. Later only for admin users.",
                            phase: "Phase 4")
                    } label: {
                        Label("Admin", systemImage: "wrench.and.screwdriver")
                    }
                }
                Section("App") {
                    NavigationLink {
                        EnvironmentScreen()
                    } label: {
                        LabeledContent {
                            Text(environment.settings.useDemoData ? "Demo data" : environment.settings.selected.title)
                        } label: {
                            Label("Environment", systemImage: "server.rack")
                        }
                    }
                    LabeledContent("Version", value: Self.versionText)
                }
                Section {
                    Text("Nothing in this app is investment advice.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
            .themedScroll()
            .navigationTitle("More")
        }
    }

    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

#Preview {
    MoreScreen()
        .environment(AppEnvironmentModel())
        .preferredColorScheme(.dark)
}

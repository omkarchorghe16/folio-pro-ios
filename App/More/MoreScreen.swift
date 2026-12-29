import FolioKit
import SwiftUI

/// The profile, settings and security of the account, Admin tools (admin account only), About and the legal pages, the backend
/// environment and the app version.
struct MoreScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section("Account") {
                        // The admin account is not a person: it has no profile or settings, only its sign out.
                        if !environment.session.isAdmin {
                            NavigationLink {
                                ProfileScreen()
                            } label: {
                                Label("Profile", systemImage: "person.crop.circle")
                            }
                            NavigationLink {
                                SettingsScreen()
                            } label: {
                                Label("Settings", systemImage: "gearshape")
                            }
                        }
                        NavigationLink {
                            AccountScreen()
                        } label: {
                            Label("Account and security", systemImage: "lock")
                        }
                    }
                    Section("Yours") {
                        if environment.switches.isOn("notes") {
                            NavigationLink {
                                NotesScreen()
                            } label: {
                                Label("Notes", systemImage: "note.text")
                            }
                        }
                        NavigationLink {
                            OfflineScreen()
                        } label: {
                            Label("Offline use", systemImage: "arrow.down.circle")
                        }
                    }
                    // The admin tools are for the admin account only (demo data shows them for the UI tests).
                    if environment.session.isAdmin || environment.settings.useDemoData {
                        Section("Tools") {
                            NavigationLink {
                                AdminScreen()
                            } label: {
                                Label("Admin", systemImage: "wrench.and.screwdriver")
                            }
                        }
                    }
                    Section("About") {
                        ForEach(SiteInfoScreen.Page.allCases) { page in
                            NavigationLink {
                                SiteInfoScreen(page: page)
                            } label: {
                                Label(page.rawValue, systemImage: page.systemImage)
                            }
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
                .compactRow()
            }
            .themedScroll()
            .navigationTitle("More")
            .navigationBarTitleDisplayMode(.inline)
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

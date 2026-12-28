import FolioKit
import SwiftUI

/// Saves everything on the phone, for when the Mac with the server and the database is off.
struct OfflineScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @State private var size = 0
    @State private var confirmsClear = false
    @State private var connection: String?
    @State private var isConnecting = false

    var body: some View {
        @Bindable var download = environment.offlineDownload
        List {
            Section {
                if environment.settings.useDemoData {
                    Text("Demo data needs no server, so there is nothing to save.").foregroundStyle(Theme.muted)
                } else if download.isRunning {
                    ProgressView(value: Double(download.doneParts), total: Double(max(download.allParts, 1))) {
                        Text(download.part.map { "Saving: \($0)" } ?? "Saving…")
                    }
                    Button("Stop", systemImage: "stop.fill") { download.stop() }.frame(minHeight: 44)
                } else {
                    Button("Save everything now", systemImage: "arrow.down.circle") {
                        Task {
                            await download.run(environment.makeOfflineReads())
                            size = environment.savedDataSize
                        }
                    }
                    .frame(minHeight: 44)
                }
                LabeledContent("Last saved", value: download.savedAt?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
                LabeledContent("Room on this phone", value: size.formatted(.byteCount(style: .file)))
                if let message = download.message {
                    Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
                }
            } footer: {
                Text("Saves your portfolio, watchlists, latest prices, AI analyses, notes and, for an admin, the admin lists. Keep the app open until it is done.")
            }
            .listRowBackground(Theme.panel)

            Section {
                Toggle("Save once a day", isOn: $download.isAutomatic).frame(minHeight: 44)
            } footer: {
                Text("When you open the app and the server answers.")
            }
            .listRowBackground(Theme.panel)

            Section {
                Text("You can read everything that was saved. Prices stay as they were at that time.")
                Text("New prices, new AI analyses and every change need the server, so a change made offline is not kept.")
                Button {
                    Task { await connect() }
                } label: {
                    HStack {
                        Text("Connect again")
                        Spacer()
                        if isConnecting { ProgressView() }
                    }
                }
                .frame(minHeight: 44)
                .disabled(isConnecting || environment.settings.useDemoData)
                if let connection { Text(connection).foregroundStyle(Theme.muted) }
            } header: {
                Text("While the server is off")
            }
            .listRowBackground(Theme.panel)

            Section {
                Button("Remove saved data", role: .destructive) { confirmsClear = true }.frame(minHeight: 44)
            } footer: {
                Text("Signing out removes it too.")
            }
            .listRowBackground(Theme.panel)
        }
        .themedScroll()
        .navigationTitle("Offline use")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { size = environment.savedDataSize }
        .confirmPopup("Remove the saved data?", message: "Until it is saved again, the app shows nothing while the server is off.",
                      isPresented: $confirmsClear, confirmTitle: "Remove", role: .destructive) {
            environment.clearSavedData()
            size = environment.savedDataSize
        }
    }

    private func connect() async {
        isConnecting = true
        connection = await environment.reconnect() ? "Connected." : "The server still does not answer."
        isConnecting = false
    }
}

#Preview {
    NavigationStack { OfflineScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

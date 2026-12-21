import FolioKit
import SwiftUI

/// Decides what the person sees: the sign in screens, the forced password change, or the app (behind the Face ID lock when it
/// is on). Demo data (UI tests, previews) skips sign in.
struct RootGate: View {
    @Environment(AppEnvironmentModel.self) private var environment
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var scenePhase
    @State private var askRecoveryCode = false
    @State private var showAccount = false
    @State private var checkedCode = false

    var body: some View {
        Group {
            if environment.settings.useDemoData {
                RootTabView()
            } else if !environment.session.isSignedIn {
                SignInScreen()
            } else if environment.session.mustChangePassword {
                ChoosePasswordScreen()
            } else {
                RootTabView()
                    .id(environment.session.userID)
                    .task(id: environment.session.userID) { await offerRecoveryCode() }
                    .alert("Make a recovery code?", isPresented: $askRecoveryCode) {
                        Button("Not now", role: .cancel) {}
                        Button("Make it") { showAccount = true }
                    } message: {
                        Text("You have no recovery code yet. Without it you cannot reset a forgotten password yourself.")
                    }
                    .fullScreenCover(isPresented: $showAccount) {
                        NavigationStack {
                            AccountScreen().toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { showAccount = false } } }
                        }
                    }
            }
        }
        .overlay {
            if lock.isLocked && environment.session.isSignedIn && !environment.settings.useDemoData {
                LockScreen(lock: lock) { Task { await environment.session.signOut() } }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { lock.lockIfEnabled() }
        }
        .onChange(of: environment.session.isSignedIn) { _, signedIn in
            if !signedIn { lock.reset(); checkedCode = false }
        }
    }

    /// An account made before recovery codes has none; ask once per sign in whether to make one.
    private func offerRecoveryCode() async {
        guard !checkedCode, !environment.session.isAdmin, let service = environment.makeAccountsService() else { return }
        checkedCode = true
        if let account = try? await service.account(), account.hasRecoveryCode == false { askRecoveryCode = true }
    }
}

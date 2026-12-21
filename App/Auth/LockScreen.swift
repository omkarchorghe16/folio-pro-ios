import FolioKit
import SwiftUI

/// Covers the app while it is locked: nothing behind it is readable or tappable. Face ID (or the passcode) opens it.
struct LockScreen: View {
    let lock: AppLock
    let signOut: () -> Void

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(Theme.primary).accessibilityHidden(true)
                Text("Folio Pro is locked").font(.title3.bold())
                if lock.failed {
                    Text("\(lock.methodName) did not open it.").foregroundStyle(Theme.muted)
                }
                Button("Unlock with \(lock.methodName)") { Task { await lock.unlock() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(lock.isChecking)
                Button("Sign out", role: .destructive, action: signOut)
            }
            .padding()
        }
        .task { await lock.unlock() }
    }
}

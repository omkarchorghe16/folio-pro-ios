import Foundation
import LocalAuthentication
import Observation

/// Asks the phone to check the person (Face ID, Touch ID or the passcode). Tests use a fake.
public protocol BiometricAuthenticating: Sendable {
    /// True when the phone can check the person (Face ID or Touch ID set up, or at least a passcode).
    func isAvailable() -> Bool
    /// "Face ID", "Touch ID" or "Passcode", for the labels.
    func methodName() -> String
    func authenticate(reason: String) async -> Bool
}

public struct DeviceAuthenticator: BiometricAuthenticating {
    public init() {}

    public func isAvailable() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    public func methodName() -> String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "Passcode"
        }
    }

    /// Face ID or Touch ID, with the phone's passcode as the fallback when the face is not recognized.
    public func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

/// Keeps the choice between launches.
public protocol LockSettingStoring: Sendable {
    func isEnabled() -> Bool
    func setEnabled(_ enabled: Bool)
}

public struct UserDefaultsLockSetting: LockSettingStoring {
    private let key = "folio.lock.enabled"
    private nonisolated(unsafe) let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func isEnabled() -> Bool { defaults.bool(forKey: key) }
    public func setEnabled(_ enabled: Bool) { defaults.set(enabled, forKey: key) }
}

/// Face ID to open the app. When on, the app is locked at launch and every time it goes to the background, and opens only after
/// the phone checks the person. The sign in itself stays in the Keychain; this only decides who may look at the app. No password
/// is stored for it.
@MainActor @Observable
public final class AppLock {
    public private(set) var isEnabled: Bool
    public private(set) var isLocked: Bool
    public private(set) var isChecking = false
    public private(set) var failed = false

    private let authenticator: any BiometricAuthenticating
    private let setting: any LockSettingStoring

    public init(authenticator: any BiometricAuthenticating = DeviceAuthenticator(), setting: any LockSettingStoring = UserDefaultsLockSetting()) {
        self.authenticator = authenticator
        self.setting = setting
        let enabled = setting.isEnabled() && authenticator.isAvailable()
        self.isEnabled = enabled
        self.isLocked = enabled
    }

    public var isAvailable: Bool { authenticator.isAvailable() }
    public var methodName: String { authenticator.methodName() }

    /// Turns the lock on after the phone has checked the person once (so a stranger cannot switch it on or off); turning it
    /// off needs the check too. Returns whether the setting changed.
    @discardableResult
    public func setEnabled(_ enabled: Bool) async -> Bool {
        guard enabled != isEnabled else { return false }
        if enabled && !authenticator.isAvailable() { return false }
        guard await authenticator.authenticate(reason: enabled ? "Turn on \(methodName) for Folio Pro" : "Turn off \(methodName) for Folio Pro")
        else { return false }
        setting.setEnabled(enabled)
        isEnabled = enabled
        isLocked = false
        failed = false
        return true
    }

    /// Called when the app goes to the background.
    public func lockIfEnabled() {
        if isEnabled { isLocked = true }
    }

    /// Asks the phone to check the person; unlocks on success.
    public func unlock() async {
        guard isLocked, !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        if await authenticator.authenticate(reason: "Open Folio Pro") {
            isLocked = false
            failed = false
        } else {
            failed = true
        }
    }

    /// After a sign out nobody is signed in, so there is nothing to protect: the next sign in starts unlocked.
    public func reset() {
        isLocked = false
        failed = false
    }
}

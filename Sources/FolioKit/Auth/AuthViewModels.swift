import Foundation
import Observation

/// The password rules the service also checks (it also refuses common passwords and one with the name or email in it, and
/// says so in its answer): 8 to 72 bytes, with a letter and a digit.
public enum PasswordRules {
    public static func problem(for password: String) -> String? {
        if password.utf8.count < 8 || password.utf8.count > 72 { return "Use 8 to 72 characters." }
        let hasLetter = password.unicodeScalars.contains { CharacterSet.letters.contains($0) }
        let hasDigit = password.unicodeScalars.contains { CharacterSet.decimalDigits.contains($0) }
        return hasLetter && hasDigit ? nil : "Use at least one letter and one digit."
    }

    static func isEmail(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".") && !trimmed.contains(" ")
    }
}

/// The sign in form.
@MainActor @Observable
public final class SignInViewModel {
    public var identifier = ""
    public var password = ""
    public private(set) var isWorking = false
    public private(set) var error: String?
    private let session: SessionModel

    public init(session: SessionModel) {
        self.session = session
    }

    public var canSubmit: Bool { !identifier.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isWorking }

    public func submit() async {
        guard canSubmit else {
            error = "Enter your email and password."
            return
        }
        isWorking = true
        error = nil
        defer { isWorking = false }
        do {
            try await session.signIn(identifier: identifier, password: password)
            password = ""
        } catch {
            self.error = Self.message(for: error)
        }
    }

    static func message(for error: Error) -> String {
        (error as? APIError)?.userMessage ?? "Sign in failed."
    }
}

/// The registration form: names, email, password and country are required; the rest is added on the web.
@MainActor @Observable
public final class RegistrationViewModel {
    public var firstName = ""
    public var lastName = ""
    public var email = ""
    public var password = ""
    public var confirmPassword = ""
    public var countryCode = ""
    public var stateCode = ""
    public private(set) var countries: [CountryOption] = []
    public private(set) var isLoading = false
    public private(set) var isWorking = false
    public private(set) var loadError: String?
    public private(set) var error: String?
    public private(set) var fieldErrors: [String: String] = [:]
    /// Set once the account is made: the recovery code, shown only now.
    public private(set) var recoveryCode: String?
    private let service: any AccountsServicing

    public init(service: any AccountsServicing) {
        self.service = service
    }

    public var states: [StateOption] { countries.first { $0.code == countryCode }?.states ?? [] }

    public func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            countries = try await service.registrationOptions().countries
        } catch {
            loadError = (error as? APIError)?.userMessage ?? "The registration form could not be loaded."
        }
    }

    /// The first problem on the form, per field, before anything is sent.
    public func problems() -> [String: String] {
        var found: [String: String] = [:]
        if firstName.trimmingCharacters(in: .whitespaces).isEmpty { found["firstName"] = "Enter your first name." }
        if lastName.trimmingCharacters(in: .whitespaces).isEmpty { found["lastName"] = "Enter your last name." }
        if !PasswordRules.isEmail(email) { found["email"] = "Enter a valid email address." }
        if let problem = PasswordRules.problem(for: password) { found["password"] = problem }
        else if password != confirmPassword { found["confirmPassword"] = "The passwords do not match." }
        if countryCode.isEmpty { found["countryCode"] = "Choose your country." }
        if !states.isEmpty && stateCode.isEmpty { found["stateCode"] = "Choose your state." }
        return found
    }

    public func submit() async {
        error = nil
        fieldErrors = problems()
        guard fieldErrors.isEmpty else {
            error = "Some answers need your attention."
            return
        }
        isWorking = true
        defer { isWorking = false }
        let request = RegistrationRequest(
            firstName: firstName.trimmingCharacters(in: .whitespaces), lastName: lastName.trimmingCharacters(in: .whitespaces),
            email: email.trimmingCharacters(in: .whitespaces), password: password, countryCode: countryCode,
            stateCode: stateCode.isEmpty ? nil : stateCode)
        do {
            recoveryCode = try await service.register(request).recoveryCode
            password = ""
            confirmPassword = ""
        } catch let failure as APIError {
            if case let .fieldProblems(_, _, fields, _) = failure { fieldErrors = fields }
            error = failure.userMessage
        } catch {
            self.error = "Registration failed."
        }
    }

    public func countryChanged() {
        stateCode = ""
    }
}

/// Forgot password without email: email, recovery code and a new password. The answer is a new code.
@MainActor @Observable
public final class ForgotPasswordViewModel {
    public var email = ""
    public var recoveryCode = ""
    public var newPassword = ""
    public var confirmPassword = ""
    public private(set) var isWorking = false
    public private(set) var error: String?
    public private(set) var fieldErrors: [String: String] = [:]
    public private(set) var newCode: String?
    private let service: any AccountsServicing

    public init(service: any AccountsServicing) {
        self.service = service
    }

    public func submit() async {
        error = nil
        var found: [String: String] = [:]
        if !PasswordRules.isEmail(email) { found["email"] = "Enter a valid email address." }
        if recoveryCode.trimmingCharacters(in: .whitespaces).isEmpty { found["recoveryCode"] = "Enter your recovery code." }
        if let problem = PasswordRules.problem(for: newPassword) { found["newPassword"] = problem }
        else if newPassword != confirmPassword { found["confirmPassword"] = "The passwords do not match." }
        fieldErrors = found
        guard found.isEmpty else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            newCode = try await service.resetWithCode(
                email: email.trimmingCharacters(in: .whitespaces), recoveryCode: recoveryCode.trimmingCharacters(in: .whitespaces),
                newPassword: newPassword)
            newPassword = ""
            confirmPassword = ""
        } catch let failure as APIError {
            if case let .fieldProblems(_, _, fields, _) = failure { fieldErrors = fields } else { error = failure.userMessage }
        } catch {
            self.error = "The password was not changed."
        }
    }
}

/// The signed-in person's account: password, recovery code and email.
@MainActor @Observable
public final class AccountSecurityViewModel {
    public private(set) var account: AccountInfo?
    public private(set) var isWorking = false
    public private(set) var error: String?
    public private(set) var fieldErrors: [String: String] = [:]
    public private(set) var message: String?
    /// A new recovery code, shown once; cleared by `dismissCode()`.
    public private(set) var newCode: String?
    private let service: any AccountsServicing
    private let session: SessionModel

    public init(service: any AccountsServicing, session: SessionModel) {
        self.service = service
        self.session = session
    }

    /// An account made before recovery codes has none and should make one.
    public var needsRecoveryCode: Bool { account?.hasRecoveryCode == false }

    public func load() async {
        do {
            account = try await service.account()
        } catch {
            self.error = (error as? APIError)?.userMessage ?? "The account could not be loaded."
        }
    }

    @discardableResult
    public func changePassword(current: String, new: String, confirm: String) async -> Bool {
        reset()
        if current.isEmpty { fieldErrors["currentPassword"] = "Enter your current password." }
        if let problem = PasswordRules.problem(for: new) { fieldErrors["newPassword"] = problem }
        else if new != confirm { fieldErrors["confirmPassword"] = "The passwords do not match." }
        guard fieldErrors.isEmpty else { return false }
        return await run("Your password was changed. Your other sign-ins were ended.") {
            try await self.service.changePassword(current: current, new: new)
            self.session.passwordChanged()
        }
    }

    @discardableResult
    public func makeRecoveryCode(password: String) async -> Bool {
        reset()
        guard !password.isEmpty else {
            fieldErrors["currentPassword"] = "Enter your password."
            return false
        }
        return await run(nil) {
            self.newCode = try await self.service.createRecoveryCode(password: password)
            if let current = self.account {
                self.account = AccountInfo(
                    id: current.id, firstName: current.firstName, lastName: current.lastName, email: current.email,
                    hasRecoveryCode: true, mustChangePassword: current.mustChangePassword)
            }
        }
    }

    @discardableResult
    public func changeEmail(to newEmail: String, password: String) async -> Bool {
        reset()
        if !PasswordRules.isEmail(newEmail) { fieldErrors["newEmail"] = "Enter a valid email address." }
        if password.isEmpty { fieldErrors["password"] = "Enter your password." }
        guard fieldErrors.isEmpty else { return false }
        return await run(nil) {
            let address = try await self.service.changeEmail(to: newEmail.trimmingCharacters(in: .whitespaces), password: password)
            self.message = "Your email is now \(address). Use it the next time you sign in."
            if let current = self.account {
                self.account = AccountInfo(
                    id: current.id, firstName: current.firstName, lastName: current.lastName, email: address,
                    hasRecoveryCode: current.hasRecoveryCode, mustChangePassword: current.mustChangePassword)
            }
        }
    }

    public func dismissCode() {
        newCode = nil
    }

    private func reset() {
        error = nil
        message = nil
        fieldErrors = [:]
    }

    private func run(_ success: String?, _ work: @MainActor () async throws -> Void) async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            try await work()
            if let success { message = success }
            return true
        } catch let failure as APIError {
            if case let .fieldProblems(_, _, fields, _) = failure { fieldErrors = fields } else if let field = failure.fieldMessage("currentPassword") { fieldErrors["currentPassword"] = field }
            error = fieldErrors.isEmpty ? failure.userMessage : "Not saved. See the marked fields."
            return false
        } catch {
            self.error = "That did not work."
            return false
        }
    }
}

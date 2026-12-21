import Foundation

/// The calls that need no sign in, or only start one: they use the base transport, never the Bearer one.
public struct AuthCalls: Sendable {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    private struct Login: Encodable, Sendable { let email: String; let password: String }
    private struct AdminLogin: Encodable, Sendable { let username: String; let password: String }
    private struct Refresh: Encodable, Sendable { let refreshToken: String }

    /// An address with an `@` signs in as a person; a name without one signs in as the admin.
    func signIn(identifier: String, password: String) async throws -> TokenAnswer {
        let name = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.contains("@") {
            return try await client.post(TokenAnswer.self, path: "/api/v1/auth/login", body: Login(email: name, password: password))
        }
        return try await client.post(TokenAnswer.self, path: "/api/v1/auth/admin/login", body: AdminLogin(username: name, password: password))
    }

    func refresh(_ token: String) async throws -> TokenAnswer {
        try await client.post(TokenAnswer.self, path: "/api/v1/auth/refresh", body: Refresh(refreshToken: token))
    }

    func logout(_ token: String) async throws {
        try await client.post(path: "/api/v1/auth/logout", body: Refresh(refreshToken: token))
    }
}

public protocol AccountsServicing: Sendable {
    func registrationOptions() async throws -> RegistrationOptions
    func register(_ request: RegistrationRequest) async throws -> RegisteredAccount
    /// Chooses a new password with the recovery code; answers the new code, shown only now.
    func resetWithCode(email: String, recoveryCode: String, newPassword: String) async throws -> String
    func account() async throws -> AccountInfo
    func changePassword(current: String, new: String) async throws
    /// Makes a new recovery code (the password is checked); the old one stops working.
    func createRecoveryCode(password: String) async throws -> String
    /// Changes the email at once (no email is sent); answers the address now in use.
    func changeEmail(to newEmail: String, password: String) async throws -> String
}

public struct AccountsService: AccountsServicing {
    private let client: APIClient

    public init(client: APIClient) {
        self.client = client
    }

    private struct Code: Decodable, Sendable { let recoveryCode: String }
    private struct Address: Decodable, Sendable { let email: String }
    private struct Reset: Encodable, Sendable { let email: String; let recoveryCode: String; let newPassword: String }
    private struct Password: Encodable, Sendable { let currentPassword: String; let newPassword: String }
    private struct Confirm: Encodable, Sendable { let currentPassword: String }
    private struct EmailChange: Encodable, Sendable { let newEmail: String; let password: String }

    public func registrationOptions() async throws -> RegistrationOptions {
        try await client.get(RegistrationOptions.self, path: "/api/v1/registration/options")
    }

    public func register(_ request: RegistrationRequest) async throws -> RegisteredAccount {
        try await client.post(RegisteredAccount.self, path: "/api/v1/registration", body: request)
    }

    public func resetWithCode(email: String, recoveryCode: String, newPassword: String) async throws -> String {
        try await client.post(
            Code.self, path: "/api/v1/auth/reset-with-code",
            body: Reset(email: email, recoveryCode: recoveryCode, newPassword: newPassword)).recoveryCode
    }

    public func account() async throws -> AccountInfo {
        try await client.getFresh(AccountInfo.self, path: "/api/v1/accounts/me")
    }

    public func changePassword(current: String, new: String) async throws {
        try await client.post(path: "/api/v1/accounts/me/password", body: Password(currentPassword: current, newPassword: new))
    }

    public func createRecoveryCode(password: String) async throws -> String {
        try await client.post(Code.self, path: "/api/v1/accounts/me/recovery-code", body: Confirm(currentPassword: password)).recoveryCode
    }

    public func changeEmail(to newEmail: String, password: String) async throws -> String {
        try await client.post(Address.self, path: "/api/v1/accounts/me/email", body: EmailChange(newEmail: newEmail, password: password)).email
    }
}

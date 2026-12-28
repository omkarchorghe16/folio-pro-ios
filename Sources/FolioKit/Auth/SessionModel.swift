import Foundation
import Observation

/// Gives the transport the access token to send and hears when the server refused it.
public protocol TokenSource: Sendable {
    func accessToken() async -> String?
    func rejected(_ token: String) async
}

/// Who is signed in. It keeps the tokens in the store, renews the access token before its few minutes run out (one renewal at
/// a time: a refresh token works once, so a second one would fail and sign the person out) and signs out when the service
/// says the sign in is over.
@MainActor @Observable
public final class SessionModel {
    public private(set) var session: AuthSession?
    /// Why the person is signed out, to show on the sign in screen (such as "Your sign in ended").
    public private(set) var notice: String?
    /// Called after a sign out or an ended sign in, so the app can drop the previous person's saved answers.
    public var onEnded: (@MainActor () -> Void)?

    private let store: any SessionStoring
    private let makeCalls: @MainActor () -> AuthCalls?
    private let now: @Sendable () -> Date
    private var renewal: Task<Bool, Never>?
    /// An access token this close to its end is renewed before it is used.
    private let renewMargin: TimeInterval = 30

    public init(
        store: any SessionStoring = InMemorySessionStore(), makeCalls: @escaping @MainActor () -> AuthCalls?,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.makeCalls = makeCalls
        self.now = now
        self.session = store.load()
    }

    public var isSignedIn: Bool { session != nil }
    public var isAdmin: Bool { session?.isAdmin ?? false }
    /// The id of the portfolio and watchlist paths: the account's own, or 1 (the admin's data).
    public var userID: Int { session?.userID ?? 1 }
    public var mustChangePassword: Bool { session?.mustChangePassword ?? false }

    /// Signs in with an email, or with the admin's name (no `@`). Throws the service's refusal.
    public func signIn(identifier: String, password: String) async throws {
        guard let calls = makeCalls() else { throw APIError.invalidURL("backend") }
        let answer = try await calls.signIn(identifier: identifier, password: password)
        notice = nil
        start(AuthSession(answer, now: now()))
    }

    /// Ends the sign in here at once and tells the service to end the refresh token (a failure is not shown).
    public func signOut() async {
        let token = session?.refreshToken
        let calls = makeCalls()
        end(notice: nil)
        if let token, let calls {
            try? await calls.logout(token)
        }
    }

    /// The person chose their own password, so a temporary one no longer forces the change.
    public func passwordChanged() {
        guard var current = session, current.mustChangePassword else { return }
        current.mustChangePassword = false
        start(current)
    }

    /// The access token to send now, renewed first when it is about to end; nil when nobody is signed in or it cannot be renewed.
    public func validAccessToken() async -> String? {
        guard let current = session else { return nil }
        if current.expiresAt.timeIntervalSince(now()) > renewMargin { return current.accessToken }
        guard current.refreshToken != nil else {
            end(notice: "Your sign in ended. Sign in again.")
            return nil
        }
        return await renew() ? session?.accessToken : nil
    }

    private func renew() async -> Bool {
        if let renewal { return await renewal.value }
        let task = Task { await self.performRenewal() }
        renewal = task
        let renewed = await task.value
        renewal = nil
        return renewed
    }

    private func performRenewal() async -> Bool {
        guard let token = session?.refreshToken, let calls = makeCalls() else { return false }
        do {
            let answer = try await calls.refresh(token)
            start(AuthSession(answer, now: now()))
            return true
        } catch let error as APIError {
            // The service refused the refresh token: the sign in is over. A service that cannot be reached or that fails (such as
            // 502 while it is off) keeps it for later, and the offline copies with it.
            if let status = error.status, [400, 401, 403].contains(status) { end(notice: "Your sign in ended. Sign in again.") }
            return false
        } catch {
            return false
        }
    }

    private func start(_ session: AuthSession) {
        self.session = session
        store.save(session)
    }

    private func end(notice: String?) {
        session = nil
        self.notice = notice
        store.clear()
        onEnded?()
    }

    fileprivate func serverRefused(_ token: String) {
        if session?.accessToken == token { end(notice: "Your sign in ended. Sign in again.") }
    }
}

extension SessionModel: TokenSource {
    public func accessToken() async -> String? { await validAccessToken() }
    public func rejected(_ token: String) async { serverRefused(token) }
}

/// Adds `Authorization: Bearer …` to the calls of the portfolio and accounts services. Sign in, refresh, sign out,
/// registration and the public site details need none, and the market data paths (not `/api/v1`) get none, except the admin
/// calls the market data service checks: the AI prompts and the job starts.
public struct AuthorizingTransport: HTTPTransport {
    private let base: any HTTPTransport
    private let tokens: any TokenSource

    public init(base: any HTTPTransport, tokens: any TokenSource) {
        self.base = base
        self.tokens = tokens
    }

    /// Every call of the three services carries the token, except the open ones: sign in and registration, the public
    /// website details, and the market service's deploy health check. The market service checks the token on every call.
    static func needsToken(_ url: URL?, method: String? = nil) -> Bool {
        guard let path = url?.path, path.hasPrefix("/api/") else { return false }
        if path == "/api/digest/health" { return false }
        guard path.hasPrefix("/api/v1/") else { return true }
        return !(path.hasPrefix("/api/v1/auth/") || path.hasPrefix("/api/v1/registration") || path.hasPrefix("/api/v1/site"))
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard Self.needsToken(request.url, method: request.httpMethod) else { return try await base.send(request) }
        var signed = request
        let token = await tokens.accessToken()
        if let token { signed.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await base.send(signed)
        if response.statusCode == 401, let token { await tokens.rejected(token) }
        return (data, response)
    }
}

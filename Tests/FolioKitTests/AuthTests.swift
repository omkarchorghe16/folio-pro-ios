import Foundation
import Testing
@testable import FolioKit

private let baseURL = URL(string: "http://test.local:8090")!

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func tokens(access: String = "a1", refresh: String? = "r1", seconds: Int = 900, role: String = "USER", id: Int? = 7,
                    mustChange: Bool = false) -> String {
    let refreshText = refresh.map { "\"\($0)\"" } ?? "null"
    let idText = id.map(String.init) ?? "null"
    return """
        {"accessToken":"\(access)","refreshToken":\(refreshText),"tokenType":"Bearer","expiresInSeconds":\(seconds),\
        "role":"\(role)","accountId":\(idText),"mustChangePassword":\(mustChange)}
        """
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current = current.addingTimeInterval(seconds) } }
}

@MainActor
private func makeSession(_ transport: StubTransport, store: InMemorySessionStore = InMemorySessionStore(), clock: TestClock = TestClock())
    -> SessionModel
{
    SessionModel(
        store: store, makeCalls: { AuthCalls(client: APIClient(baseURL: baseURL, transport: transport)) }, now: { clock.now })
}

private func bodyText(_ request: URLRequest) -> String { String(decoding: request.httpBody ?? Data(), as: UTF8.self) }

@Suite("Session")
@MainActor
struct SessionModelTests {
    @Test func signsInWithAnEmailAndKeepsTheSessionInTheStore() async throws {
        let transport = StubTransport(json: tokens())
        let store = InMemorySessionStore()
        let session = makeSession(transport, store: store)

        try await session.signIn(identifier: " asha@example.com ", password: "Sunrise2026")

        #expect(session.isSignedIn)
        #expect(session.userID == 7)
        #expect(session.isAdmin == false)
        #expect(store.load()?.accessToken == "a1")
        let request = try #require(transport.requests.first)
        #expect(request.url?.path == "/api/v1/auth/login")
        #expect(bodyText(request) == #"{"email":"asha@example.com","password":"Sunrise2026"}"#)
    }

    @Test func signsInTheAdminWithANameAndActsAsUserOne() async throws {
        let transport = StubTransport(json: tokens(refresh: nil, role: "ADMIN", id: nil))
        let session = makeSession(transport)

        try await session.signIn(identifier: "admin", password: "pw")

        #expect(transport.requests.first?.url?.path == "/api/v1/auth/admin/login")
        #expect(session.isAdmin)
        #expect(session.userID == 1)
    }

    @Test func aRefusedSignInStaysSignedOutWithTheServicesMessage() async throws {
        let session = makeSession(StubTransport(json: #"{"detail":"Email or password is not correct"}"#, status: 401))

        let error = await #expect(throws: APIError.self) { try await session.signIn(identifier: "a@b.co", password: "x") }

        #expect(error?.userMessage.contains("Email or password is not correct") == true)
        #expect(session.isSignedIn == false)
    }

    @Test func aTemporaryPasswordForcesTheChangeUntilTheNewPasswordIsSet() async throws {
        let session = makeSession(StubTransport(json: tokens(mustChange: true)))
        try await session.signIn(identifier: "asha@example.com", password: "Temp-pass-1")
        #expect(session.mustChangePassword)

        session.passwordChanged()

        #expect(session.mustChangePassword == false)
        #expect(session.isSignedIn)
    }

    @Test func signsOutAtOnceAndTellsTheServiceToEndTheRefreshToken() async throws {
        let transport = StubTransport([reply(tokens()), reply("", status: 204)])
        let store = InMemorySessionStore()
        let session = makeSession(transport, store: store)
        try await session.signIn(identifier: "asha@example.com", password: "pw1234567")
        var ended = 0
        session.onEnded = { ended += 1 }

        await session.signOut()

        #expect(session.isSignedIn == false)
        #expect(store.load() == nil)
        #expect(ended == 1)
        let last = try #require(transport.requests.last)
        #expect(last.url?.path == "/api/v1/auth/logout")
        #expect(bodyText(last) == #"{"refreshToken":"r1"}"#)
    }

    @Test func aFreshTokenIsUsedAsItIs() async throws {
        let transport = StubTransport(json: tokens(seconds: 900))
        let session = makeSession(transport)
        try await session.signIn(identifier: "asha@example.com", password: "pw1234567")

        #expect(await session.validAccessToken() == "a1")
        #expect(transport.requests.count == 1)
    }

    @Test func aTokenAboutToEndIsRenewedOnceEvenWhenTwoCallsAskTogether() async throws {
        let clock = TestClock()
        let transport = StubTransport([reply(tokens(access: "a1", refresh: "r1")), reply(tokens(access: "a2", refresh: "r2"))])
        let session = makeSession(transport, clock: clock)
        try await session.signIn(identifier: "asha@example.com", password: "pw1234567")
        clock.advance(880)

        async let first = session.validAccessToken()
        async let second = session.validAccessToken()
        let both = await [first, second]

        #expect(both == ["a2", "a2"])
        let refreshes = transport.requests.filter { $0.url?.path == "/api/v1/auth/refresh" }
        #expect(refreshes.count == 1)
        #expect(bodyText(refreshes[0]) == #"{"refreshToken":"r1"}"#)
    }

    @Test func aRefusedRefreshEndsTheSignInWithANotice() async throws {
        let clock = TestClock()
        let transport = StubTransport([reply(tokens()), reply(#"{"detail":"expired"}"#, status: 401)])
        let session = makeSession(transport, clock: clock)
        try await session.signIn(identifier: "asha@example.com", password: "pw1234567")
        clock.advance(900)

        #expect(await session.validAccessToken() == nil)
        #expect(session.isSignedIn == false)
        #expect(session.notice?.contains("Sign in again") == true)
    }

    @Test func anUnreachableServiceKeepsTheSignInForLater() async throws {
        let clock = TestClock()
        let transport = StubTransport([reply(tokens()), .init(error: URLError(.notConnectedToInternet))])
        let session = makeSession(transport, clock: clock)
        try await session.signIn(identifier: "asha@example.com", password: "pw1234567")
        clock.advance(900)

        #expect(await session.validAccessToken() == nil)
        #expect(session.isSignedIn)
    }

    @Test func theAdminHasNoRefreshTokenSoAnEndedTokenEndsTheSignIn() async throws {
        let clock = TestClock()
        let session = makeSession(StubTransport(json: tokens(refresh: nil, role: "ADMIN", id: nil)), clock: clock)
        try await session.signIn(identifier: "admin", password: "pw")
        clock.advance(900)

        #expect(await session.validAccessToken() == nil)
        #expect(session.isSignedIn == false)
    }

    @Test func aSavedSessionIsPickedUpAtLaunch() {
        let saved = AuthSession(accessToken: "x", refreshToken: "y", expiresAt: .distantFuture, role: .user, accountId: 9)
        let session = makeSession(StubTransport([]), store: InMemorySessionStore(saved))
        #expect(session.isSignedIn)
        #expect(session.userID == 9)
    }
}

@Suite("Authorizing transport")
@MainActor
struct AuthorizingTransportTests {
    private actor Tokens: TokenSource {
        var token: String?
        private(set) var refused: [String] = []
        init(_ token: String?) { self.token = token }
        func accessToken() async -> String? { token }
        func rejected(_ token: String) async { refused.append(token) }
    }

    private func send(_ path: String, status: Int = 200, token: String? = "tok") async throws -> (URLRequest, Tokens) {
        let base = StubTransport(json: "{}", status: status)
        let tokens = Tokens(token)
        let transport = AuthorizingTransport(base: base, tokens: tokens)
        _ = try await transport.send(URLRequest(url: baseURL.appending(path: path)))
        return (try #require(base.requests.first), tokens)
    }

    @Test func addsTheTokenToPortfolioAndAccountsCalls() async throws {
        for path in ["/api/v1/users/7/portfolio-entries/us", "/api/v1/accounts/me", "/api/v1/admin/accounts", "/api/v1/watchlist-stocks", "/api/market/us"] {
            let (request, _) = try await send(path)
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok", "\(path)")
        }
    }

    @Test func leavesSignInRegistrationAndSiteCallsAlone() async throws {
        for path in ["/api/v1/auth/login", "/api/v1/auth/refresh", "/api/v1/registration", "/api/v1/registration/options", "/api/v1/site",
                     "/api/digest/health", "/healthz"] {
            let (request, _) = try await send(path)
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil, "\(path)")
        }
    }

    @Test func addsTheTokenToEveryCallOfTheMarketService() async throws {
        let adminCalls: [(String, String)] = [("GET", "/api/prompts"), ("PUT", "/api/prompts/ipo-analysis"), ("DELETE", "/api/prompts/x"),
                                              ("POST", "/api/digest/run"), ("POST", "/api/india/nse/sync"),
                                              ("POST", "/api/us/nasdaq/sync"), ("POST", "/api/mutual-funds/sync")]
        for (method, path) in adminCalls {
            let base = StubTransport(json: "{}", status: 200)
            var request = URLRequest(url: baseURL.appending(path: path))
            request.httpMethod = method
            _ = try await AuthorizingTransport(base: base, tokens: Tokens("tok")).send(request)
            #expect(base.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer tok", "\(method) \(path)")
        }
        for (method, path) in [("GET", "/api/mutual-funds/sync"), ("POST", "/api/stocks/us/analysis"), ("GET", "/api/market/us")] {
            let base = StubTransport(json: "{}", status: 200)
            var request = URLRequest(url: baseURL.appending(path: path))
            request.httpMethod = method
            _ = try await AuthorizingTransport(base: base, tokens: Tokens("tok")).send(request)
            #expect(base.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer tok", "\(method) \(path)")
        }
        for (method, path) in [("GET", "/api/digest/health")] {
            let base = StubTransport(json: "{}", status: 200)
            var request = URLRequest(url: baseURL.appending(path: path))
            request.httpMethod = method
            _ = try await AuthorizingTransport(base: base, tokens: Tokens("tok")).send(request)
            #expect(base.requests.first?.value(forHTTPHeaderField: "Authorization") == nil, "\(method) \(path)")
        }
    }

    @Test func tellsTheSessionWhenTheServerRefusesTheToken() async throws {
        let (_, tokens) = try await send("/api/v1/accounts/me", status: 401)
        #expect(await tokens.refused == ["tok"])
    }

    @Test func sendsNoHeaderWhenNobodyIsSignedIn() async throws {
        let (request, tokens) = try await send("/api/v1/accounts/me", status: 401, token: nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(await tokens.refused.isEmpty)
    }

    @Test func aRefusedTokenSignsTheSessionOut() async throws {
        let saved = AuthSession(accessToken: "tok", refreshToken: "r", expiresAt: .distantFuture, role: .user, accountId: 7)
        let session = makeSession(StubTransport([]), store: InMemorySessionStore(saved))
        let transport = AuthorizingTransport(base: StubTransport(json: "{}", status: 401), tokens: session)

        _ = try await transport.send(URLRequest(url: baseURL.appending(path: "/api/v1/users/7/portfolio-entries/us")))

        #expect(session.isSignedIn == false)
        #expect(session.notice != nil)
    }
}

@Suite("Field problems")
struct FieldProblemTests {
    @Test func aRefusedFormNamesTheFields() async throws {
        let body = #"{"status":409,"detail":"An account with this email already exists","details":{"email":"An account with this email already exists"}}"#
        let client = APIClient(baseURL: baseURL, transport: StubTransport(json: body, status: 409))

        let error = await #expect(throws: APIError.self) { try await client.get([String].self, path: "/x") }

        #expect(error?.fieldMessage("email") == "An account with this email already exists")
        #expect(error?.status == 409)
        #expect(error?.userMessage.contains("already exists") == true)
    }

    @Test func anEmptyDetailsStaysAnOrdinaryServerError() async throws {
        let client = APIClient(baseURL: baseURL, transport: StubTransport(json: #"{"detail":"Registration is closed","details":{}}"#, status: 403))
        let error = await #expect(throws: APIError.self) { try await client.get([String].self, path: "/x") }
        #expect(error == .server(status: 403, message: "Registration is closed", requestID: nil))
    }
}

/// An answer for each call, in order, or an error.
private final class FakeAccounts: AccountsServicing, @unchecked Sendable {
    var countries = [
        CountryOption(code: "GB", name: "United Kingdom"),
        CountryOption(code: "US", name: "United States", states: [StateOption(code: "CA", name: "California")]),
    ]
    var failure: (any Error)?
    private(set) var registered: [RegistrationRequest] = []
    private(set) var resets: [(String, String, String)] = []
    private(set) var passwords: [(String, String)] = []
    var info = AccountInfo(id: 7, firstName: "Asha", lastName: "Rao", email: "asha@example.com", hasRecoveryCode: false)

    func registrationOptions() async throws -> RegistrationOptions {
        if let failure { throw failure }
        return RegistrationOptions(countries: countries)
    }
    func register(_ request: RegistrationRequest) async throws -> RegisteredAccount {
        if let failure { throw failure }
        registered.append(request)
        return RegisteredAccount(id: 9, email: request.email, recoveryCode: "K7QD-M2XP-9TBH-4WVE")
    }
    func resetWithCode(email: String, recoveryCode: String, newPassword: String) async throws -> String {
        if let failure { throw failure }
        resets.append((email, recoveryCode, newPassword))
        return "AAAA-BBBB-CCCC-DDDD"
    }
    func account() async throws -> AccountInfo {
        if let failure { throw failure }
        return info
    }
    func changePassword(current: String, new: String) async throws {
        if let failure { throw failure }
        passwords.append((current, new))
    }
    func createRecoveryCode(password: String) async throws -> String {
        if let failure { throw failure }
        return "NEW1-CODE-2345-6789"
    }
    func changeEmail(to newEmail: String, password: String) async throws -> String {
        if let failure { throw failure }
        return newEmail
    }
}

extension RegistrationOptions {
    init(countries: [CountryOption]) {
        let data = try! JSONEncoder().encode(countries.map { CountryBox(code: $0.code, name: $0.name, currencyCode: $0.currencyCode, states: $0.states.map { StateBox(code: $0.code, name: $0.name) }) })
        self = try! JSONDecoder().decode(RegistrationOptions.self, from: Data(#"{"countries":"#.utf8) + data + Data("}".utf8))
    }
}
private struct StateBox: Encodable { let code: String; let name: String }
private struct CountryBox: Encodable { let code: String; let name: String; let currencyCode: String?; let states: [StateBox] }

@Suite("Registration, recovery and account")
@MainActor
struct AccountViewModelTests {
    private func fill(_ model: RegistrationViewModel) {
        model.firstName = "Asha"
        model.lastName = "Rao"
        model.email = "asha@example.com"
        model.password = "Sunrise2026"
        model.confirmPassword = "Sunrise2026"
        model.countryCode = "GB"
    }

    @Test func passwordRulesMatchTheService() {
        #expect(PasswordRules.problem(for: "short1") != nil)
        #expect(PasswordRules.problem(for: "onlyletters") != nil)
        #expect(PasswordRules.problem(for: "12345678") != nil)
        #expect(PasswordRules.problem(for: String(repeating: "a1", count: 37)) != nil)
        #expect(PasswordRules.problem(for: "Sunrise2026") == nil)
    }

    @Test func registrationChecksTheFormBeforeSending() async {
        let service = FakeAccounts()
        let model = RegistrationViewModel(service: service)
        await model.submit()
        #expect(Set(model.fieldErrors.keys) == ["firstName", "lastName", "email", "password", "countryCode"])
        #expect(service.registered.isEmpty)

        fill(model)
        model.countryCode = "US"
        await model.load()
        #expect(model.problems()["stateCode"] != nil)
    }

    @Test func registrationSendsOnlyTheRequiredAnswersAndKeepsTheRecoveryCode() async throws {
        let service = FakeAccounts()
        let model = RegistrationViewModel(service: service)
        await model.load()
        fill(model)

        await model.submit()

        #expect(model.recoveryCode == "K7QD-M2XP-9TBH-4WVE")
        #expect(model.password.isEmpty)
        let sent = try #require(service.registered.first)
        #expect(sent.stateCode == nil && sent.website == "")
        let json = String(decoding: try JSONEncoder().encode(sent), as: UTF8.self)
        #expect(!json.contains("dateOfBirth") && !json.contains("industryIds"))
    }

    @Test func aTakenEmailMarksTheEmailField() async {
        let service = FakeAccounts()
        service.failure = APIError.fieldProblems(status: 409, message: "taken", fields: ["email": "An account with this email already exists"], requestID: nil)
        let model = RegistrationViewModel(service: service)
        fill(model)

        await model.submit()

        #expect(model.fieldErrors["email"] == "An account with this email already exists")
        #expect(model.recoveryCode == nil)
    }

    @Test func registrationShowsWhyTheFormCouldNotLoad() async {
        let service = FakeAccounts()
        service.failure = APIError.network("offline")
        let model = RegistrationViewModel(service: service)
        await model.load()
        #expect(model.loadError != nil)
    }

    @Test func forgotPasswordNeedsEmailCodeAndAGoodPassword() async {
        let service = FakeAccounts()
        let model = ForgotPasswordViewModel(service: service)
        await model.submit()
        #expect(Set(model.fieldErrors.keys) == ["email", "recoveryCode", "newPassword"])
        model.email = "asha@example.com"
        model.recoveryCode = "K7QD-M2XP-9TBH-4WVE"
        model.newPassword = "Moonrise2027"
        model.confirmPassword = "Different2027"
        await model.submit()
        #expect(model.fieldErrors["confirmPassword"] != nil)
        #expect(service.resets.isEmpty)
    }

    @Test func forgotPasswordResetsAndShowsTheNewCode() async {
        let service = FakeAccounts()
        let model = ForgotPasswordViewModel(service: service)
        model.email = " asha@example.com "
        model.recoveryCode = "k7qd m2xp 9tbh 4wve"
        model.newPassword = "Moonrise2027"
        model.confirmPassword = "Moonrise2027"

        await model.submit()

        #expect(model.newCode == "AAAA-BBBB-CCCC-DDDD")
        #expect(service.resets.first?.0 == "asha@example.com")
        #expect(service.resets.first?.1 == "k7qd m2xp 9tbh 4wve")
    }

    @Test func aWrongCodeMarksTheCodeField() async {
        let service = FakeAccounts()
        service.failure = APIError.fieldProblems(status: 400, message: nil, fields: ["recoveryCode": "The email or the recovery code is not correct"], requestID: nil)
        let model = ForgotPasswordViewModel(service: service)
        model.email = "asha@example.com"
        model.recoveryCode = "AAAA-BBBB-CCCC-DDDD"
        model.newPassword = "Moonrise2027"
        model.confirmPassword = "Moonrise2027"
        await model.submit()
        #expect(model.fieldErrors["recoveryCode"]?.contains("not correct") == true)
        #expect(model.newCode == nil)
    }

    @Test func anAccountWithoutACodeIsToldToMakeOneAndGetsItShownOnce() async {
        let service = FakeAccounts()
        let session = makeSession(StubTransport([]))
        let model = AccountSecurityViewModel(service: service, session: session)
        await model.load()
        #expect(model.needsRecoveryCode)

        let empty = await model.makeRecoveryCode(password: "")
        #expect(empty == false)
        #expect(model.fieldErrors["currentPassword"] != nil)

        #expect(await model.makeRecoveryCode(password: "Sunrise2026"))
        #expect(model.newCode == "NEW1-CODE-2345-6789")
        #expect(model.needsRecoveryCode == false)
        model.dismissCode()
        #expect(model.newCode == nil)
    }

    @Test func changingThePasswordChecksTheFormThenClearsTheForcedChange() async throws {
        let service = FakeAccounts()
        let saved = AuthSession(accessToken: "t", refreshToken: "r", expiresAt: .distantFuture, role: .user, accountId: 7, mustChangePassword: true)
        let session = makeSession(StubTransport([]), store: InMemorySessionStore(saved))
        let model = AccountSecurityViewModel(service: service, session: session)

        #expect(await model.changePassword(current: "", new: "short", confirm: "short") == false)
        #expect(Set(model.fieldErrors.keys) == ["currentPassword", "newPassword"])
        #expect(await model.changePassword(current: "Temp-pass-1", new: "Moonrise2027", confirm: "Moonrise2027"))
        #expect(service.passwords.first?.1 == "Moonrise2027")
        #expect(session.mustChangePassword == false)
        #expect(model.message?.contains("changed") == true)
    }

    @Test func aWrongCurrentPasswordIsMarked() async {
        let service = FakeAccounts()
        service.failure = APIError.fieldProblems(status: 400, message: nil, fields: ["currentPassword": "The password is not correct"], requestID: nil)
        let model = AccountSecurityViewModel(service: service, session: makeSession(StubTransport([])))
        #expect(await model.changePassword(current: "Wrong-pass1", new: "Moonrise2027", confirm: "Moonrise2027") == false)
        #expect(model.fieldErrors["currentPassword"] == "The password is not correct")
    }

    @Test func theEmailChangesAtOnce() async {
        let service = FakeAccounts()
        let model = AccountSecurityViewModel(service: service, session: makeSession(StubTransport([])))
        await model.load()
        #expect(await model.changeEmail(to: "nope", password: "") == false)
        #expect(await model.changeEmail(to: "new@example.com", password: "Sunrise2026"))
        #expect(model.account?.email == "new@example.com")
        #expect(model.message?.contains("new@example.com") == true)
    }

    @Test func signInChecksBothAnswersAndShowsTheServicesMessage() async {
        let session = makeSession(StubTransport(json: #"{"detail":"Too many wrong passwords"}"#, status: 429))
        let model = SignInViewModel(session: session)
        await model.submit()
        #expect(model.error == "Enter your email and password.")
        model.identifier = "asha@example.com"
        model.password = "x"
        await model.submit()
        #expect(model.error?.contains("Too many wrong passwords") == true)
        #expect(session.isSignedIn == false)
    }

    @Test func signInClearsThePasswordOnSuccess() async {
        let session = makeSession(StubTransport(json: tokens()))
        let model = SignInViewModel(session: session)
        model.identifier = "asha@example.com"
        model.password = "Sunrise2026"
        await model.submit()
        #expect(session.isSignedIn)
        #expect(model.password.isEmpty)
    }
}

private final class FakeAuthenticator: BiometricAuthenticating, @unchecked Sendable {
    var available = true
    var succeeds = true
    private(set) var asked = 0
    func isAvailable() -> Bool { available }
    func methodName() -> String { "Face ID" }
    func authenticate(reason: String) async -> Bool { asked += 1; return succeeds }
}

private final class MemoryLockSetting: LockSettingStoring, @unchecked Sendable {
    var enabled: Bool
    init(_ enabled: Bool = false) { self.enabled = enabled }
    func isEnabled() -> Bool { enabled }
    func setEnabled(_ enabled: Bool) { self.enabled = enabled }
}

@Suite("App lock")
@MainActor
struct AppLockTests {
    @Test func isOffAndOpenByDefault() {
        let lock = AppLock(authenticator: FakeAuthenticator(), setting: MemoryLockSetting())
        #expect(lock.isEnabled == false)
        #expect(lock.isLocked == false)
        lock.lockIfEnabled()
        #expect(lock.isLocked == false)
    }

    @Test func turningItOnNeedsThePhoneToCheckThePerson() async {
        let phone = FakeAuthenticator()
        let setting = MemoryLockSetting()
        let lock = AppLock(authenticator: phone, setting: setting)

        phone.succeeds = false
        #expect(await lock.setEnabled(true) == false)
        #expect(lock.isEnabled == false && setting.enabled == false)

        phone.succeeds = true
        #expect(await lock.setEnabled(true))
        #expect(lock.isEnabled && setting.enabled)
        #expect(lock.isLocked == false)
    }

    @Test func cannotBeTurnedOnWithoutFaceIdOrAPasscode() async {
        let phone = FakeAuthenticator()
        phone.available = false
        let lock = AppLock(authenticator: phone, setting: MemoryLockSetting())
        #expect(await lock.setEnabled(true) == false)
        #expect(phone.asked == 0)
    }

    @Test func locksAtLaunchAndInTheBackgroundAndOpensAfterTheCheck() async {
        let phone = FakeAuthenticator()
        let lock = AppLock(authenticator: phone, setting: MemoryLockSetting(true))
        #expect(lock.isLocked)

        phone.succeeds = false
        await lock.unlock()
        #expect(lock.isLocked && lock.failed)

        phone.succeeds = true
        await lock.unlock()
        #expect(lock.isLocked == false && lock.failed == false)

        lock.lockIfEnabled()
        #expect(lock.isLocked)
    }

    @Test func aSavedChoiceIsIgnoredWhenThePhoneCanNoLongerCheck() {
        let phone = FakeAuthenticator()
        phone.available = false
        let lock = AppLock(authenticator: phone, setting: MemoryLockSetting(true))
        #expect(lock.isEnabled == false && lock.isLocked == false)
    }

    @Test func turningItOffNeedsTheCheckToo() async {
        let phone = FakeAuthenticator()
        let lock = AppLock(authenticator: phone, setting: MemoryLockSetting(true))
        await lock.unlock()
        phone.succeeds = false
        #expect(await lock.setEnabled(false) == false)
        #expect(lock.isEnabled)
        phone.succeeds = true
        #expect(await lock.setEnabled(false))
        #expect(lock.isEnabled == false)
    }
}

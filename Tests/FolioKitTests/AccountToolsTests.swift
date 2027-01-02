import Foundation
import Testing
@testable import FolioKit

private func reply(_ text: String, status: Int = 200) -> StubTransport.Reply { .init(status: status, body: Data(text.utf8)) }

private func client(_ transport: any HTTPTransport) -> APIClient {
    APIClient(baseURL: URL(string: "http://mac.local:8090")!, transport: transport)
}

private func body(_ request: URLRequest) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
}

private let profileJSON = """
{"id":7,"firstName":"Demo","lastName":"Investor","email":"demo@example.com","dateOfBirth":"1990-04-02","age":36,
 "countryCode":"US","countryName":"United States","currencyCode":"USD","stateCode":"IL","stateName":"Illinois","city":"Springfield",
 "profession":{"id":2,"name":"Teacher"},"annualIncome":90000.0,"riskTolerance":6,"retirementTargetYear":2055,
 "investmentFocus":[{"industryId":10,"industryName":"Software","sectorName":"Technology"}],"createdAt":"2026-12-01T10:00:00"}
"""

private let optionsJSON = """
{"countries":[{"code":"US","name":"United States","currencyCode":"USD","states":[{"code":"IL","name":"Illinois"}]}],
 "professions":[{"id":2,"name":"Teacher"}],
 "sectors":[{"id":1,"name":"Technology","industries":[{"id":10,"name":"Software"}]}]}
"""

struct ProfileModelTests {
    @Test func readsTheWholeProfileAndTheOptionLists() async throws {
        // Through the client, which reads the services' dates.
        let profile = try await client(StubTransport(json: profileJSON)).get(Profile.self, path: "/api/v1/accounts/me")
        #expect(profile.fullName == "Demo Investor" && profile.profession?.name == "Teacher" && profile.investmentFocus.count == 1)
        #expect(profile.annualIncome == 90_000 && profile.retirementTargetAmount == nil)
        let options = try JSONDecoder().decode(RegistrationOptions.self, from: Data(optionsJSON.utf8))
        #expect(options.professions.count == 1 && options.sectors.first?.industries.first?.name == "Software")
        // An older service without the lists still decodes.
        let plain = try JSONDecoder().decode(RegistrationOptions.self, from: Data(#"{"countries":[]}"#.utf8))
        #expect(plain.professions.isEmpty && plain.sectors.isEmpty)
    }

    @Test func aMissingPreferenceCountsAsItsDefault() throws {
        let preferences = try JSONDecoder().decode(Preferences.self, from: Data(#"{"hideAmounts":true,"aiProvider":"GROQ"}"#.utf8))
        #expect(preferences.hideAmounts && preferences.defaultMarket == "US" && preferences.dateFormat == "DMY")
    }

    @Test func aMissingSiteDetailIsEmptyAndRegistrationStaysOpen() throws {
        let site = try JSONDecoder().decode(SiteSettings.self, from: Data(#"{"legalName":"Acme","email":"a@b.co"}"#.utf8))
        #expect(site.registrationOpen && site.phone.isEmpty)
        #expect(site.contactLines.map(\.label) == ["Company", "Email"])
    }

    @Test func activityTitlesReadAsWords() {
        #expect(ActivityLine(id: 1, event: "PASSWORD_CHANGED").title == "Password changed")
        #expect(ActivityPage(activity: [], page: 0, size: 20, total: 21).hasMore)
        #expect(!ActivityPage(activity: [], page: 1, size: 20, total: 21).hasMore)
    }
}

@MainActor
struct ProfileViewModelTests {
    @Test func loadsAndSavesTheWholeForm() async {
        let transport = StubTransport([reply(optionsJSON), reply(profileJSON), reply(profileJSON.replacingOccurrences(of: "Springfield", with: "Chicago"))])
        let model = ProfileViewModel(service: ProfileService(client: client(transport)))
        await model.load()
        #expect(model.firstName == "Demo" && model.annualIncome == "90000" && model.industryIDs == [10] && model.states.count == 1)
        model.city = "Chicago"
        model.annualIncome = "95,000"
        await model.save()
        #expect(model.message == "Saved." && model.error == nil)
        let sent = transport.requests.last.map(body) ?? [:]
        #expect(transport.requests.last?.httpMethod == "PUT" && transport.requests.last?.url?.path == "/api/v1/accounts/me")
        #expect(sent["city"] as? String == "Chicago" && sent["annualIncome"] as? Double == 95_000)
        #expect(sent["professionId"] as? Int == 2 && sent["industryIds"] as? [Int] == [10] && sent["website"] as? String == "")
        #expect(sent["email"] == nil && sent["password"] == nil)
    }

    @Test func catchesProblemsBeforeSending() async {
        let transport = StubTransport([reply(optionsJSON), reply(profileJSON)])
        let model = ProfileViewModel(service: ProfileService(client: client(transport)))
        await model.load()
        model.firstName = " "
        model.dateOfBirth = "02/04/1990"
        model.annualIncome = "lots"
        model.retirementTargetYear = "soon"
        await model.save()
        #expect(Set(model.problems().keys) == ["firstName", "dateOfBirth", "annualIncome", "retirementTargetYear"])
        #expect(model.error != nil && transport.requests.count == 2)
    }

    @Test func showsTheServicesOwnFieldMessage() async {
        let refusal = reply(#"{"detail":"Check the form","details":{"city":"Too long"}}"#, status: 400)
        let transport = StubTransport([reply(optionsJSON), reply(profileJSON), refusal])
        let model = ProfileViewModel(service: ProfileService(client: client(transport)))
        await model.load()
        await model.save()
        #expect(model.fieldErrors["city"] == "Too long" && model.message == nil)
    }

    @Test func aFailedLoadSaysSo() async {
        let model = ProfileViewModel(service: ProfileService(client: client(StubTransport(json: "{}", status: 500))))
        await model.load()
        #expect(model.loadError?.hasPrefix("The profile could not be loaded.") == true)
    }
}

@MainActor
struct SettingsViewModelTests {
    @Test func aChangeIsSavedAndAFailurePutsItBack() async {
        let saved = #"{"defaultMarket":"INDIA","hideAmounts":true,"dateFormat":"ISO","numberFormat":"INDIAN","compactTables":false,"aiProvider":"GROQ","theme":"DARK"}"#
        let transport = StubTransport([reply("{}"), reply(saved), reply("{}", status: 500)])
        let model = SettingsViewModel(service: PreferencesService(client: client(transport)))
        await model.change { $0.hideAmounts = true }
        #expect(!model.preferences.hideAmounts && transport.requests.count == 0, "nothing is sent before the settings are loaded")
        await model.load()
        await model.change { $0.hideAmounts = true; $0.defaultMarket = "INDIA" }
        #expect(model.preferences.defaultMarket == "INDIA" && model.preferences.aiProvider == "GROQ")
        #expect(transport.requests.last?.httpMethod == "PUT" && transport.requests.last?.url?.path == "/api/v1/accounts/me/preferences")
        await model.change { $0.theme = "LIGHT" }
        #expect(model.preferences.theme == "DARK" && model.error != nil)
    }
}

@MainActor
struct SiteViewModelTests {
    @Test func theTextShowsEvenWhenTheDetailsDoNotLoad() async {
        let model = SiteInfoViewModel(service: SiteService(client: client(StubTransport(json: "{}", status: 500))))
        await model.load()
        #expect(model.site == .empty && !SiteInfo.about.isEmpty && !SiteInfo.disclaimer.isEmpty && !SiteInfo.privacy.isEmpty)
    }

    @Test func theAdminSavesTheDetails() async {
        let transport = StubTransport([reply(#"{"legalName":"Acme","registrationOpen":true}"#), reply(#"{"legalName":"Acme Ltd","registrationOpen":false}"#)])
        let model = SiteEditorViewModel(service: SiteService(client: client(transport)))
        await model.load()
        #expect(!model.hasChanges)
        model.draft.legalName = "Acme Ltd"
        model.draft.registrationOpen = false
        #expect(model.hasChanges)
        await model.save()
        #expect(model.message == "Saved." && !model.hasChanges && !model.saved.registrationOpen)
        #expect(transport.requests.last?.httpMethod == "PUT" && transport.requests.last?.url?.path == "/api/v1/admin/site")
        #expect(body(transport.requests.last!)["registrationOpen"] as? Bool == false)
    }
}

@MainActor
struct AdminAccountsTests {
    private let people = #"{"accounts":[{"id":8,"firstName":"Lo","lastName":"Cked","email":"lo@example.com","status":"ACTIVE","role":"USER","locked":true,"hasRecoveryCode":false,"mustChangePassword":false}],"page":0,"size":25,"total":1}"#

    @Test func unlockTemporaryPasswordAndDelete() async throws {
        let transport = StubTransport([reply(people), reply(#"{"wasLocked":true}"#), reply(#"{"temporaryPassword":"Temp-1234"}"#), reply("", status: 204)])
        let model = AdminPeopleViewModel(service: AdminAccountsService(client: client(transport)))
        await model.reload()
        let person = try #require(model.people.first)
        #expect(person.locked && !person.hasRecoveryCode && model.total == 1)
        await model.unlock(person)
        #expect(model.people.first?.locked == false && model.notice?.contains("can sign in again") == true)
        await model.issueTemporaryPassword(person)
        #expect(model.temporaryPassword?.password == "Temp-1234" && model.people.first?.mustChangePassword == true)
        model.dismissTemporaryPassword()
        #expect(model.temporaryPassword == nil)
        await model.delete(person)
        #expect(model.people.isEmpty && model.total == 0)
        #expect(transport.requests.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" } == [
            "GET /api/v1/admin/accounts", "POST /api/v1/admin/accounts/8/unlock",
            "POST /api/v1/admin/accounts/8/temporary-password", "DELETE /api/v1/admin/accounts/8",
        ])
    }

    @Test func theServiceSearchesEveryPageAndEachPersonHasOneStatus() async throws {
        let transport = StubTransport(json: people)
        let model = AdminPeopleViewModel(service: AdminAccountsService(client: client(transport)))
        model.search = " Lo@example "
        await model.reload()
        let query = URLComponents(url: try #require(transport.requests.first?.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(query.first { $0.name == "q" }?.value == "Lo@example" && query.first { $0.name == "page" }?.value == "0")
        #expect(model.people.first?.statusTitle == "Locked")
        #expect(AdminPerson(id: 1, firstName: "A", lastName: "B", email: "a@b.co").statusTitle == "Active")
        #expect(AdminPerson(id: 1, firstName: "A", lastName: "B", email: "a@b.co", status: "DELETED").statusTitle == "Deleted")
        #expect(AdminPerson(id: 1, firstName: "A", lastName: "B", email: "a@b.co", status: "DISABLED").statusTitle == "Switched off")
        // No search text: no q at all.
        let plain = StubTransport(json: people)
        await AdminPeopleViewModel(service: AdminAccountsService(client: client(plain))).reload()
        #expect(plain.requests.first?.url?.query?.contains("q=") == false)
    }

    @Test func anAdminsDetailsAreChangedWithPut() async throws {
        let transport = StubTransport([
            reply(#"{"id":3,"username":"ops","firstName":"Op","lastName":"Erator","email":"ops@example.com","status":"ACTIVE"}"#),
            reply(#"{"id":3,"username":"ops2","firstName":"Op","lastName":"Erator","email":"new@example.com","status":"ACTIVE"}"#),
        ])
        let model = AdminAdminsViewModel(service: AdminAccountsService(client: client(transport)))
        _ = await model.add(NewAdmin(username: "ops", firstName: "Op", lastName: "Erator", email: "ops@example.com"))
        let admin = try #require(model.admins.first)
        #expect(await model.update(admin, to: NewAdmin(username: "ops2", firstName: "Op", lastName: "Erator", email: "new@example.com")))
        #expect(transport.requests[1].httpMethod == "PUT" && transport.requests[1].url?.path == "/api/v1/admin/admins/3")
        #expect(body(transport.requests[1])["username"] as? String == "ops2" && model.admins.first?.email == "new@example.com")
    }

    @Test func anAdminChangeThatTheServiceRefusesIsShown() async throws {
        let transport = StubTransport([
            reply(#"{"id":3,"username":"ops","firstName":"Op","lastName":"Erator","email":"ops@example.com","status":"ACTIVE"}"#),
            reply(#"{"detail":"An admin with this username already exists"}"#, status: 409),
        ])
        let model = AdminAdminsViewModel(service: AdminAccountsService(client: client(transport)))
        _ = await model.add(NewAdmin(username: "ops", firstName: "Op", lastName: "Erator", email: "ops@example.com"))
        let admin = try #require(model.admins.first)
        #expect(await model.update(admin, to: NewAdmin(username: "admin", firstName: "Op", lastName: "Erator", email: "ops@example.com")) == false)
        #expect(model.error?.contains("already exists") == true && model.admins.first?.username == "ops")
    }

    @Test func aFailureIsShownAndNothingChanges() async throws {
        let transport = StubTransport([reply(people), reply(#"{"detail":"No."}"#, status: 403)])
        let model = AdminPeopleViewModel(service: AdminAccountsService(client: client(transport)))
        await model.reload()
        await model.delete(try #require(model.people.first))
        #expect(model.people.count == 1 && model.error?.contains("No.") == true)
    }

    @Test func addingAnAdminChecksTheAnswersFirst() async {
        let bad = NewAdmin(username: "ab", firstName: "", lastName: "X", email: "nope")
        #expect(Set(AdminAdminsViewModel.problems(for: bad).keys) == ["username", "firstName", "email"])
        let good = NewAdmin(username: "ops", firstName: "Op", lastName: "Erator", email: "ops@example.com")
        #expect(AdminAdminsViewModel.problems(for: good).isEmpty)
        let transport = StubTransport([reply(#"{"id":3,"username":"ops","firstName":"Op","lastName":"Erator","email":"ops@example.com","status":"ACTIVE"}"#)])
        let model = AdminAdminsViewModel(service: AdminAccountsService(client: client(transport)))
        #expect(await model.add(good))
        #expect(model.admins.count == 1 && transport.requests[0].url?.path == "/api/v1/admin/admins")
        #expect(body(transport.requests[0])["password"] == nil, "no password is sent: the new admin gets an email")
    }

    @Test func anAdminPasswordFollowsTheRules() async throws {
        let transport = StubTransport([reply("", status: 204)])
        let model = AdminAdminsViewModel(service: AdminAccountsService(client: client(transport)))
        let admin = AdminAccountInfo(id: 3, username: "ops", firstName: "Op", lastName: "E", email: "o@e.co")
        #expect(await model.setPassword(admin, to: "short") == false && transport.requests.isEmpty)
        #expect(await model.setPassword(admin, to: "Longer-pass-1"))
        #expect(transport.requests[0].httpMethod == "PUT" && transport.requests[0].url?.path == "/api/v1/admin/admins/3/password")
        #expect(body(transport.requests[0])["newPassword"] as? String == "Longer-pass-1")
        await model.resendInvite(admin)
        #expect(transport.requests[1].url?.path == "/api/v1/admin/admins/3/invite")
    }

    @Test func anAdminIsSwitchedOffAndOn() async throws {
        let off = #"{"id":3,"username":"ops","firstName":"Op","lastName":"E","email":"o@e.co","status":"DISABLED"}"#
        let on = #"{"id":3,"username":"ops","firstName":"Op","lastName":"E","email":"o@e.co","status":"ACTIVE"}"#
        let transport = StubTransport([reply(off), reply(on), reply(#"{"detail":"You cannot switch off your own account"}"#, status: 400)])
        let model = AdminAdminsViewModel(service: AdminAccountsService(client: client(transport)))
        let admin = AdminAccountInfo(id: 3, username: "ops", firstName: "Op", lastName: "E", email: "o@e.co")
        await model.setEnabled(admin, false)
        #expect(transport.requests[0].httpMethod == "POST" && transport.requests[0].url?.path == "/api/v1/admin/admins/3/disable")
        #expect(model.notice?.contains("switched off") == true)
        await model.setEnabled(admin, true)
        #expect(transport.requests[1].url?.path == "/api/v1/admin/admins/3/enable")
        await model.setEnabled(admin, false)
        #expect(model.error?.contains("cannot switch off your own account") == true)
    }

    private let matrix = """
    [{"key":"dashboard","label":"Dashboard","access":{"ADMIN":true,"USER":true}},
     {"key":"link-fund-groww","label":"Groww","access":{"ADMIN":true,"USER":true}},
     {"key":"sectors","label":"Sectors","access":{"ADMIN":true,"USER":true},"markets":["US","INDIA"],
      "marketAccess":{"US":{"ADMIN":true,"USER":true},"INDIA":{"ADMIN":true,"USER":true}}}]
    """

    @Test func pageAccessSendsOnlyWhatChanged() async {
        let transport = StubTransport([reply(matrix), reply(matrix.replacingOccurrences(of: #""USER":true}},"#, with: #""USER":true}},"#))])
        let model = PageAccessViewModel(service: AdminAccountsService(client: client(transport)))
        await model.load()
        #expect(!model.hasChanges && model.pages.map(\.key) == ["dashboard", "sectors"], "website switches are not pages")
        model.setOpen(false, page: "dashboard", role: .user)
        model.set(false, market: .india, page: "sectors", role: .user)
        #expect(model.changes.count == 2)
        let dashboard = model.changes.first { $0.key == "dashboard" }
        #expect(dashboard?.isEnabled == false && dashboard?.usEnabled == nil)
        let sectors = model.changes.first { $0.key == "sectors" }
        #expect(sectors?.indiaEnabled == false && sectors?.isEnabled == nil && sectors?.role == .user)
        model.discard()
        #expect(!model.hasChanges)
        model.setOpen(false, page: "dashboard", role: .user)
        await model.submit()
        let sent = body(transport.requests.last!)
        #expect(transport.requests.last?.httpMethod == "PUT" && transport.requests.last?.url?.path == "/api/v1/admin/features")
        let changes = sent["changes"] as? [[String: Any]]
        #expect(changes?.count == 1 && changes?.first?["key"] as? String == "dashboard" && changes?.first?["role"] as? String == "USER")
        #expect(changes?.first?["isEnabled"] as? Bool == false && changes?.first?["usEnabled"] == nil)
        #expect(model.notice?.hasPrefix("Saved.") == true)
    }

    @Test func activityAndSignInsPageThrough() async {
        let page = #"{"activity":[{"id":1,"event":"LOGIN_SUCCESS","occurredAt":"2026-12-20T10:00:00Z"}],"page":0,"size":20,"total":30}"#
        let transport = StubTransport([reply(page), reply(page)])
        let service = AdminAccountsService(client: client(transport))
        let list = ActivityListModel { page, size in try await service.activity(page: page, size: size, accountID: 7) }
        await list.reload()
        #expect(list.lines.count == 1 && list.hasMore)
        await list.loadMore()
        #expect(list.lines.count == 2)
        #expect(transport.requests[1].url?.query?.contains("page=1") == true && transport.requests[1].url?.query?.contains("accountId=7") == true)

        let signIns = SignInsViewModel(loader: { [SignInInfo(id: "a", current: true), SignInInfo(id: "b")] }, ender: { _ in })
        await signIns.load()
        await signIns.end(SignInInfo(id: "a", current: true))
        #expect(signIns.signIns.count == 2, "the sign in being used is never ended from here")
        await signIns.end(SignInInfo(id: "b"))
        #expect(signIns.signIns.map(\.id) == ["a"])
    }
}

@MainActor
struct ImportAndColumnsTests {
    @Test func aCsvFileIsSentAsAMultipartFormWithTheMarketAndUser() async throws {
        let transport = StubTransport(json: #"{"watchlistsCreated":1,"itemsCreated":4,"itemsSkipped":2}"#)
        let model = CsvImportViewModel(kind: .watchlists, market: .india, service: ImportService(client: client(transport), userID: 7))
        await model.run(fileName: "lists.csv", contents: Data("Tech,Banks\nTCS,HDFC\n".utf8))
        #expect(model.result == "4 stocks added, 1 new list, 2 already there." && model.error == nil)
        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "POST" && request.url?.path == "/api/v1/watchlists/import")
        #expect(request.url?.query == "market=India&userId=7")
        let type = request.value(forHTTPHeaderField: "Content-Type") ?? ""
        #expect(type.hasPrefix("multipart/form-data; boundary="))
        let text = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        #expect(text.contains(#"name="file"; filename="lists.csv""#) && text.contains("Tech,Banks") && text.contains(String(type.dropFirst(30))))
    }

    @Test func etfTypesGoToTheMarketsCatalogue() async throws {
        let transport = StubTransport(json: #"{"market":"US","categoriesAdded":2,"etfsAdded":5,"membershipsAdded":5,"rowsSkipped":1}"#)
        let model = CsvImportViewModel(kind: .etfTypes, market: .us, service: ImportService(client: client(transport), userID: 1))
        await model.run(fileName: "us.csv", contents: Data("Large cap\nSPY\n".utf8))
        #expect(model.result == "2 types and 5 ETFs added, 1 rows skipped.")
        #expect(transport.requests[0].url?.path == "/api/v1/etf-catalog/us/import")
    }

    @Test func anEmptyOrHugeFileIsNotSent() async {
        let transport = StubTransport(json: "{}")
        let model = CsvImportViewModel(kind: .watchlists, market: .us, service: ImportService(client: client(transport), userID: 1))
        await model.run(fileName: "a.csv", contents: Data())
        #expect(model.error == "The file is empty.")
        await model.run(fileName: "a.csv", contents: Data(count: ImportService.maximumBytes + 1))
        #expect(model.error?.contains("too large") == true && transport.requests.isEmpty)
        model.fail("No access.")
        #expect(model.error == "The file could not be read. No access.")
    }

    @Test func aRefusedImportShowsTheReason() async {
        let transport = StubTransport(json: #"{"detail":"Admin only"}"#, status: 403)
        let model = CsvImportViewModel(kind: .etfTypes, market: .us, service: ImportService(client: client(transport), userID: 1))
        await model.run(fileName: "a.csv", contents: Data("x".utf8))
        #expect(model.result == nil && model.error?.contains("Admin only") == true)
    }

    @Test func columnsFallBackToTheDefaultsWhenNoneWereSaved() async throws {
        let transport = StubTransport([reply(#"{"detail":"none"}"#, status: 404)])
        let service = ColumnPreferencesService(client: client(transport), userID: 7)
        #expect(try await service.columns() == WatchlistColumn.defaultKeys)
        #expect(transport.requests[0].url?.path == "/api/v1/users/7/watchlist-column-preferences")
    }

    @Test func aSavedHighAndLowAreReadAsTheRangeColumn() async throws {
        let saved = #"{"columns":[{"columnKey":"week52Low","displayOrder":3},{"columnKey":"symbol","displayOrder":1},{"columnKey":"week52High","displayOrder":2}]}"#
        let service = ColumnPreferencesService(client: client(StubTransport([reply(saved)])), userID: 7)
        #expect(try await service.columns() == ["symbol", "week52Range"])
    }

    @Test func choosingMovingAndSavingColumns() async throws {
        let saved = #"{"columns":[{"columnKey":"price","displayOrder":2},{"columnKey":"symbol","displayOrder":1}]}"#
        let after = #"{"columns":[{"columnKey":"symbol","displayOrder":1},{"columnKey":"peRatio","displayOrder":2},{"columnKey":"price","displayOrder":3}]}"#
        let transport = StubTransport([reply(saved), reply(after)])
        let model = ColumnChooserViewModel(service: ColumnPreferencesService(client: client(transport), userID: 7))
        await model.load()
        #expect(model.chosen == ["symbol", "price"] && !model.hasChanges, "the saved order wins over the stored order of the rows")
        model.toggle("peRatio")
        model.move(from: IndexSet(integer: 2), to: 1)
        #expect(model.chosen == ["symbol", "peRatio", "price"] && model.hasChanges)
        #expect(await model.save())
        let sent = try #require(try JSONSerialization.jsonObject(with: transport.requests[1].httpBody ?? Data()) as? [String: [[String: Any]]])
        #expect(sent["columns"]?.map { $0["columnKey"] as? String } == ["symbol", "peRatio", "price"])
        #expect(sent["columns"]?.map { $0["displayOrder"] as? Int } == [1, 2, 3])
        model.toggle("symbol"); model.toggle("peRatio"); model.toggle("price")
        #expect(await model.save() == false && model.error == "Choose at least one column.")
        model.reset()
        #expect(model.chosen == WatchlistColumn.defaultKeys)
    }

    @Test func theColumnListIsTheWebsAndKeysAreUnique() {
        let keys = WatchlistColumn.all.map(\.key)
        #expect(Set(keys).count == keys.count && keys.count > 100)
        #expect(WatchlistColumn.groups.first == "Overview" && WatchlistColumn.label(for: "peRatio") == "P/E")
        #expect(WatchlistColumn.all.first { $0.key == "marketCap" }?.isAmount == true)
        #expect(WatchlistColumn.all.first { $0.key == "roe" }?.isPercent == true)
    }
}

@MainActor
struct PageSwitchesTests {
    private let json = """
    [{"key":"portfolio","label":"Portfolio","isEnabled":false},
     {"key":"sectors","label":"Sectors","isEnabled":true,"usEnabled":false,"indiaEnabled":true,"markets":["US","INDIA"]},
     {"key":"ipo","label":"IPO","isEnabled":true,"usEnabled":false,"indiaEnabled":false,"markets":["US","INDIA"]},
     {"key":"crypto","label":"Crypto"}]
    """

    @Test func aPageIsOnUntilTheListSaysOtherwise() async throws {
        let switches = PageSwitches()
        #expect(switches.isOn("portfolio") && switches.isOn("anything"), "nothing is hidden before the list arrives")
        let transport = StubTransport(json: json)
        await switches.refresh(using: FeaturesService(client: client(transport)))
        #expect(transport.requests.first?.url?.path == "/api/v1/accounts/features")
        #expect(!switches.isOn("portfolio"))
        #expect(switches.isOn("sectors") && switches.isOn("sectors", market: "INDIA") && !switches.isOn("sectors", market: "US"))
        #expect(!switches.isOn("ipo"), "a page with every market off is closed")
        #expect(switches.isOn("crypto"), "a missing isEnabled counts as on")
        #expect(switches.isAnyOn(["portfolio", "crypto"]) && !switches.isAnyOn(["portfolio", "ipo"]))
    }

    /// Answers the list of the web app, or that of the iOS app when it is asked for.
    private struct ListPerApp: HTTPTransport {
        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            let isOn = request.url?.query() != "platform=IOS"
            let body = #"[{"key":"crypto","isEnabled":"# + "\(isOn)" + #"},{"key":"link-fund-groww","isEnabled":"# + "\(isOn)}]"
            return (Data(body.utf8),
                    HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func websitesFollowTheSwitchesOfTheIosAppAndPagesThoseOfTheWeb() async {
        let switches = PageSwitches()
        await switches.refresh(using: FeaturesService(client: client(ListPerApp())))
        #expect(switches.isOn("crypto") && !switches.isOn("link-fund-groww"))
        #expect(switches.features?.count == 2)
    }

    @Test func aWebsiteTheAdminSwitchedOffIsLeftOut() {
        let switches = PageSwitches(features: [PageFeature(key: "link-fund-groww", isEnabled: false)])
        let links = ResearchLinks.fundLinks(slug: "alpha", isin: "INF000000001")
        #expect(switches.allowed(links).map(\.name) == ["Zerodha Coin", "5paisa", "ClearTax"])
        #expect(PageSwitches().allowed(links).count == 4, "every website shows until the list arrives")
    }

    @Test func listsTheMarketsOfAPageThatAreLeftOn() async {
        let json = """
        [{"key":"sectors","isEnabled":true,"usEnabled":false,"indiaEnabled":true,"markets":["US","INDIA"]},
         {"key":"etfs","isEnabled":true,"markets":["US","INDIA"]},
         {"key":"ipo","isEnabled":false,"markets":["US","INDIA"]},
         {"key":"watchlist-us","isEnabled":false}]
        """
        let switches = PageSwitches()
        #expect(switches.markets(for: "sectors", of: ResearchMarket.self) == [.us, .india], "everything is on before the list arrives")
        await switches.refresh(using: FeaturesService(client: client(StubTransport(json: json))))
        #expect(switches.markets(for: "sectors", of: ResearchMarket.self) == [.india])
        #expect(switches.markets(for: "etfs", of: WatchlistMarket.self) == [.us, .india])
        #expect(switches.markets(for: "ipo", of: WatchlistMarket.self).isEmpty)
        #expect(switches.watchlistMarkets() == [.india])
    }

    @Test func aFailedOrRecentLoadChangesNothing() async throws {
        let switches = PageSwitches()
        await switches.refresh(using: FeaturesService(client: client(StubTransport(json: json))))
        let failing = StubTransport(json: "{}", status: 500)
        await switches.refresh(using: FeaturesService(client: client(failing)), force: true)
        #expect(!switches.isOn("portfolio"), "the list there is stays when a load fails")
        let again = StubTransport(json: "[]")
        await switches.refresh(using: FeaturesService(client: client(again)))
        #expect(again.requests.isEmpty, "a list under 30 seconds old is not asked for again")
        switches.reset()
        #expect(switches.isOn("portfolio"))
    }
}

@MainActor
struct NextPersonStartsCleanTests {
    @Test func signingOutRemovesTheSavedAnswersAndThePageSwitches() async {
        let directory = FileManager.default.temporaryDirectory.appending(path: "folio-cache-\(UUID().uuidString)", directoryHint: .isDirectory)
        let cache = ResponseCache(directory: directory)
        let environment = AppEnvironmentModel(store: MemorySettingsStore(EnvironmentSettings(devHost: "mac.local:8090")), cache: cache)
        cache.store(Data("one person's portfolio".utf8), key: "k")
        await environment.switches.refresh(using: FeaturesService(client: client(StubTransport(json: #"[{"key":"portfolio","isEnabled":false}]"#))))
        #expect(cache.load("k") != nil && !environment.switches.isOn("portfolio"))

        await environment.session.signOut()

        #expect(cache.load("k") == nil, "the next person never sees the last person's saved answers")
        #expect(environment.switches.isOn("portfolio") && environment.switches.features == nil)
    }
}

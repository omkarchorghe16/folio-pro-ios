import Foundation
import Observation

func userMessage(_ error: any Error) -> String {
    (error as? APIError)?.userMessage ?? error.localizedDescription
}

/// The profile form: every answer is text or a choice until it is saved, so a half-typed number is never lost.
@MainActor @Observable
public final class ProfileViewModel {
    public var firstName = ""
    public var lastName = ""
    /// `yyyy-MM-dd`, or empty.
    public var dateOfBirth = ""
    public var countryCode = ""
    public var stateCode = ""
    public var city = ""
    public var address = ""
    public var professionID: Int?
    public var annualIncome = ""
    public var riskTolerance: Int?
    public var riskCapacity: Int?
    public var retirementTargetAmount = ""
    public var retirementTargetYear = ""
    public var currentYearTarget = ""
    public var industryIDs: Set<Int> = []

    public private(set) var profile: Profile?
    public private(set) var options = RegistrationOptions(countries: [])
    public private(set) var isLoading = false
    public private(set) var isSaving = false
    public private(set) var loadError: String?
    public private(set) var error: String?
    public private(set) var message: String?
    public private(set) var fieldErrors: [String: String] = [:]

    private let service: any ProfileServicing

    public init(service: any ProfileServicing) {
        self.service = service
    }

    public var states: [StateOption] { options.countries.first { $0.code == countryCode }?.states ?? [] }

    public func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            // The lists first, one call at a time: a failed list leaves the form without choices, not without the profile.
            options = (try? await service.options()) ?? options
            show(try await service.profile())
        } catch is CancellationError {
            return
        } catch {
            loadError = "The profile could not be loaded. " + userMessage(error)
        }
    }

    private func show(_ loaded: Profile) {
        profile = loaded
        firstName = loaded.firstName
        lastName = loaded.lastName
        dateOfBirth = loaded.dateOfBirth ?? ""
        countryCode = loaded.countryCode
        stateCode = loaded.stateCode ?? ""
        city = loaded.city ?? ""
        address = loaded.address ?? ""
        professionID = loaded.profession?.id
        annualIncome = Self.text(loaded.annualIncome)
        riskTolerance = loaded.riskTolerance
        riskCapacity = loaded.riskCapacity
        retirementTargetAmount = Self.text(loaded.retirementTargetAmount)
        retirementTargetYear = loaded.retirementTargetYear.map(String.init) ?? ""
        currentYearTarget = Self.text(loaded.currentYearTarget)
        industryIDs = Set(loaded.investmentFocus.map(\.industryId))
    }

    private static func text(_ number: Double?) -> String {
        guard let number else { return "" }
        return number == number.rounded() ? String(Int(number)) : String(number)
    }

    /// A number typed with spaces or thousands separators; nil for an empty box.
    static func number(_ text: String) -> Double?? {
        let cleaned = text.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        if cleaned.isEmpty { return .some(nil) }
        guard let value = Double(cleaned), value >= 0 else { return nil }
        return .some(value)
    }

    /// The problems on the form, per field, before anything is sent.
    public func problems() -> [String: String] {
        var found: [String: String] = [:]
        if firstName.trimmingCharacters(in: .whitespaces).isEmpty { found["firstName"] = "Enter your first name." }
        if lastName.trimmingCharacters(in: .whitespaces).isEmpty { found["lastName"] = "Enter your last name." }
        if countryCode.isEmpty { found["countryCode"] = "Choose your country." }
        if !states.isEmpty && stateCode.isEmpty { found["stateCode"] = "Choose your state." }
        if !dateOfBirth.isEmpty && Self.date(dateOfBirth) == nil { found["dateOfBirth"] = "Use the form 1990-04-02." }
        for (key, text) in [("annualIncome", annualIncome), ("retirementTargetAmount", retirementTargetAmount), ("currentYearTarget", currentYearTarget)]
        where Self.number(text) == nil {
            found[key] = "Enter a number, or leave it empty."
        }
        if !retirementTargetYear.isEmpty && Int(retirementTargetYear.trimmingCharacters(in: .whitespaces)) == nil {
            found["retirementTargetYear"] = "Enter a year such as 2055."
        }
        return found
    }

    static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter.date(from: text)
    }

    public func save() async {
        message = nil
        error = nil
        fieldErrors = problems()
        guard fieldErrors.isEmpty, var current = profile else {
            if !fieldErrors.isEmpty { error = "Some answers need your attention." }
            return
        }
        current.firstName = firstName.trimmingCharacters(in: .whitespaces)
        current.lastName = lastName.trimmingCharacters(in: .whitespaces)
        current.dateOfBirth = dateOfBirth.isEmpty ? nil : dateOfBirth
        current.countryCode = countryCode
        current.stateCode = stateCode.isEmpty ? nil : stateCode
        current.city = city.trimmingCharacters(in: .whitespaces).nilIfEmpty
        current.address = address.trimmingCharacters(in: .whitespaces).nilIfEmpty
        current.profession = professionID.flatMap { id in options.professions.first { $0.id == id } }
        current.annualIncome = Self.number(annualIncome) ?? nil
        current.riskTolerance = riskTolerance
        current.riskCapacity = riskCapacity
        current.retirementTargetAmount = Self.number(retirementTargetAmount) ?? nil
        current.retirementTargetYear = Int(retirementTargetYear.trimmingCharacters(in: .whitespaces))
        current.currentYearTarget = Self.number(currentYearTarget) ?? nil
        var update = ProfileUpdate(current)
        update.industryIds = industryIDs.sorted()
        isSaving = true
        defer { isSaving = false }
        do {
            show(try await service.save(update))
            message = "Saved."
        } catch is CancellationError {
            return
        } catch let failure as APIError {
            if case let .fieldProblems(_, _, fields, _) = failure { fieldErrors = fields }
            error = failure.userMessage
        } catch {
            self.error = userMessage(error)
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// The Settings choices. A change is saved at once and put back when the save fails.
@MainActor @Observable
public final class SettingsViewModel {
    public private(set) var preferences = Preferences.standard
    public private(set) var isLoaded = false
    public private(set) var isSaving = false
    public private(set) var error: String?
    private let service: any PreferencesServicing

    public init(service: any PreferencesServicing) {
        self.service = service
    }

    public func load() async {
        error = nil
        do {
            preferences = try await service.preferences()
            isLoaded = true
        } catch is CancellationError {
            return
        } catch {
            self.error = "Your settings could not be loaded. " + userMessage(error)
        }
    }

    /// Applies one change, saves the whole record and keeps what the service answers.
    public func change(_ edit: (inout Preferences) -> Void) async {
        guard isLoaded, !isSaving else { return }
        var wanted = preferences
        edit(&wanted)
        guard wanted != preferences else { return }
        let before = preferences
        preferences = wanted
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            preferences = try await service.save(wanted)
        } catch is CancellationError {
            preferences = before
        } catch {
            preferences = before
            self.error = "Your setting could not be saved. " + userMessage(error)
        }
    }
}

/// A list of sign-in activity, a page at a time: the person's own, or the admin's view of everyone.
@MainActor @Observable
public final class ActivityListModel {
    public private(set) var lines: [ActivityLine] = []
    public private(set) var isLoading = false
    public private(set) var hasMore = false
    public private(set) var error: String?
    private var page = 0
    private let size = 20
    private let loader: @Sendable (Int, Int) async throws -> ActivityPage

    public init(loader: @escaping @Sendable (Int, Int) async throws -> ActivityPage) {
        self.loader = loader
    }

    public func reload() async {
        page = 0
        lines = []
        await loadMore()
    }

    public func loadMore() async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            let answer = try await loader(page, size)
            lines += answer.activity
            hasMore = answer.hasMore
            page += 1
        } catch is CancellationError {
            return
        } catch {
            self.error = "The activity could not be loaded. " + userMessage(error)
        }
    }
}

/// The active sign-ins of the signed-in person (or, for the admin, of everyone), with a way to end one.
@MainActor @Observable
public final class SignInsViewModel {
    public private(set) var signIns: [SignInInfo] = []
    public private(set) var isLoading = false
    public private(set) var error: String?
    private let loader: @Sendable () async throws -> [SignInInfo]
    private let ender: @Sendable (String) async throws -> Void

    public init(loader: @escaping @Sendable () async throws -> [SignInInfo], ender: @escaping @Sendable (String) async throws -> Void) {
        self.loader = loader
        self.ender = ender
    }

    public func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            signIns = try await loader()
        } catch is CancellationError {
            return
        } catch {
            self.error = "The sign-ins could not be loaded. " + userMessage(error)
        }
    }

    public func end(_ signIn: SignInInfo) async {
        guard !signIn.current else { return }
        do {
            try await ender(signIn.id)
            signIns.removeAll { $0.id == signIn.id }
        } catch is CancellationError {
            return
        } catch {
            self.error = "That sign-in could not be ended. " + userMessage(error)
        }
    }
}

/// The company details and store links the admin edits, and the registration switch.
@MainActor @Observable
public final class SiteEditorViewModel {
    public var draft = SiteSettings.empty
    public private(set) var saved = SiteSettings.empty
    public private(set) var isLoaded = false
    public private(set) var isSaving = false
    public private(set) var error: String?
    public private(set) var message: String?
    private let service: any SiteServicing

    public init(service: any SiteServicing) {
        self.service = service
    }

    public var hasChanges: Bool { isLoaded && draft != saved }

    public func load() async {
        error = nil
        do {
            saved = try await service.site()
            draft = saved
            isLoaded = true
        } catch is CancellationError {
            return
        } catch {
            self.error = "The website details could not be loaded. " + userMessage(error)
        }
    }

    public func save() async {
        guard hasChanges, !isSaving else { return }
        isSaving = true
        error = nil
        message = nil
        defer { isSaving = false }
        do {
            saved = try await service.save(draft)
            draft = saved
            message = "Saved."
        } catch is CancellationError {
            return
        } catch {
            self.error = "The details could not be saved. " + userMessage(error)
        }
    }
}

/// The About, Disclaimer, Privacy and Terms screens: the static text, and the contact details when the service has them.
@MainActor @Observable
public final class SiteInfoViewModel {
    public private(set) var site = SiteSettings.empty
    private let service: any SiteServicing

    public init(service: any SiteServicing) {
        self.service = service
    }

    /// A failed load leaves the details empty, so the text still shows.
    public func load() async {
        site = (try? await service.site()) ?? site
    }
}

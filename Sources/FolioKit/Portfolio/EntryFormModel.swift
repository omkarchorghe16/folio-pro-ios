import Foundation
import Observation

/// One asset type or sub asset type as typed; both amounts blank means not held.
public struct EntryRow: Equatable, Identifiable, Sendable {
    public let code: String
    /// The asset type of a sub asset type; nil for an asset type.
    public let parent: String?
    public var name: String
    /// Name in the database; empty for one that is not saved yet.
    let savedName: String
    public var isHidden: Bool
    let savedHidden: Bool
    public var invested: String
    public var value: String

    public var id: String { code }
    public var isNew: Bool { savedName.isEmpty }
    public var isBlank: Bool {
        invested.trimmingCharacters(in: .whitespaces).isEmpty && value.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// Edits the current month's amounts of one market (the rules of the web app's `portfolio-entry-rows.ts`): amounts,
/// adding, renaming, hiding and deleting asset types and sub asset types.
@MainActor @Observable
public final class EntryFormModel {
    public enum State: Equatable, Sendable {
        case loading, ready
        case failed(String)
    }

    public enum SaveOutcome: Equatable, Sendable {
        /// `retyped` are the holding-backed asset types whose amounts changed; those now show the typed amount.
        case saved(retyped: [String])
        /// Saving would remove every entry of a saved month; call again with `confirmedClear`.
        case needsConfirmation
        case notSaved
    }

    static let amountDigits = 13

    public private(set) var state: State = .loading
    public var rows: [EntryRow] = []
    public private(set) var isSaving = false
    public private(set) var error: String?
    public private(set) var isMonthSaved = false
    /// True when the amounts were copied from an earlier month.
    public private(set) var isSuggestion = false

    public let market: WatchlistMarket
    /// `yyyy-MM`, fixed while the form is open so that it saves the month it loaded.
    public let month: String
    private var loaded: [EntryRow] = []
    private let service: any PortfolioServicing
    private let decimalSeparator: String

    public init(service: any PortfolioServicing, market: WatchlistMarket, now: Date = .now,
                calendar: Calendar = .current, decimalSeparator: String = Locale.current.decimalSeparator ?? ".") {
        self.service = service
        self.market = market
        month = Self.month(of: now, calendar: calendar)
        self.decimalSeparator = decimalSeparator
    }

    /// `yyyy-MM`.
    static func month(of date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    public var hasChanges: Bool { state == .ready && rows != loaded }

    public func load() async {
        state = .loading
        error = nil
        do {
            let answer = try await service.month(market: market, month: month)
            rows = rows(of: answer)
            loaded = rows
            isMonthSaved = answer.saved
            isSuggestion = !answer.saved && answer.sourceMonth != nil
            state = .ready
        } catch {
            state = .failed(Self.message(error))
        }
    }

    public func subRows(of code: String) -> [EntryRow] { rows.filter { $0.parent == code } }

    /// Whether the asset type's amounts are the total of its sub asset types.
    public func isSummed(_ row: EntryRow) -> Bool {
        row.parent == nil && row.isBlank && subRows(of: row.code).contains { !$0.isBlank }
    }

    /// The code is picked here, so that a repeated save does not add the asset type twice.
    public func addAssetType() {
        let code = "CUSTOM_" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        rows.append(EntryRow(code: code, parent: nil, name: "", savedName: "", isHidden: false, savedHidden: false,
                             invested: "", value: ""))
    }

    /// Adds a named entry under an asset type, after that asset type's last row.
    public func addSubAssetType(to parent: String) {
        guard let last = rows.lastIndex(where: { $0.code == parent || $0.parent == parent }) else { return }
        let code = "CUSTOM_" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        rows.insert(EntryRow(code: code, parent: parent, name: "", savedName: "", isHidden: false, savedHidden: false,
                             invested: "", value: ""), at: last + 1)
    }

    /// Removes the amounts of an asset type with its sub asset types, or of a sub asset type, and hides it; earlier months
    /// keep theirs (the backend has no type delete). A type that was never saved just goes away.
    public func delete(_ code: String) {
        guard rows.contains(where: { $0.code == code }) else { return }
        rows.removeAll { ($0.code == code || $0.parent == code) && $0.isNew }
        for index in rows.indices where rows[index].code == code || rows[index].parent == code {
            rows[index].isHidden = true
            rows[index].invested = ""
            rows[index].value = ""
        }
    }

    /// Hides or shows a row, an asset type with its sub asset types. A saved month keeps its amounts; in a month that
    /// is only a suggestion, hiding clears them and showing brings them back.
    public func toggleHidden(_ code: String) {
        guard let row = rows.first(where: { $0.code == code }) else { return }
        let hidden = !row.isHidden
        for index in rows.indices where rows[index].code == code || rows[index].parent == code {
            let isTarget = rows[index].code == code
            let followsTarget = !isTarget && !rows[index].isHidden
            if isTarget { rows[index].isHidden = hidden }
            guard !isMonthSaved, isTarget || followsTarget else { continue }
            let before = loaded.first { $0.code == rows[index].code }
            rows[index].invested = hidden ? "" : before?.invested ?? ""
            rows[index].value = hidden ? "" : before?.value ?? ""
        }
    }

    public func save(confirmedClear: Bool = false) async -> SaveOutcome {
        guard state == .ready, !isSaving else { return .notSaved }
        error = problem()
        guard error == nil else { return .notSaved }
        let request = request()
        if request.entries.isEmpty {
            if !isMonthSaved && request.assetTypes.isEmpty && request.subAssetTypes.isEmpty {
                error = "Enter at least one asset."
                return .notSaved
            }
            if isMonthSaved && !confirmedClear { return .needsConfirmation }
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await service.saveMonth(market: market, month: month, request: request)
            return .saved(retyped: retypedHeldTypes())
        } catch {
            self.error = Self.message(error)
            return .notSaved
        }
    }

    // MARK: Rules

    private func rows(of answer: PortfolioMonth) -> [EntryRow] {
        let entries = Dictionary(answer.entries.map { ($0.subAssetType ?? $0.assetType, $0) }, uniquingKeysWith: { first, _ in first })
        func row(_ code: String, _ parent: String?, _ name: String, _ hidden: Bool) -> EntryRow {
            let entry = entries[code]
            return EntryRow(
                code: code, parent: parent, name: name, savedName: name, isHidden: hidden, savedHidden: hidden,
                invested: entry.map { AmountInput.text($0.investedAmount, decimalSeparator: decimalSeparator) } ?? "",
                value: entry.map { AmountInput.text($0.currentValue, decimalSeparator: decimalSeparator) } ?? "")
        }
        return answer.assetTypes.flatMap { type in
            [row(type.assetType, nil, type.name, type.hidden)] + answer.subAssetTypes
                .filter { $0.assetType == type.assetType }
                .map { row($0.subAssetType, type.assetType, $0.name, $0.hidden) }
        }
    }

    private func amount(_ text: String) -> Decimal? {
        AmountInput.parse(text, integerDigits: Self.amountDigits, fractionDigits: 2, decimalSeparator: decimalSeparator)
    }

    private func trimmedName(_ row: EntryRow) -> String { row.name.trimmingCharacters(in: .whitespaces) }

    /// The first thing that stops a save: names, then doubled amounts, then amounts that are not numbers.
    private func problem() -> String? {
        for row in rows {
            let name = trimmedName(row)
            if name.isEmpty && (!row.isNew || !row.isBlank) { return "Every asset type needs a name." }
            if !name.isEmpty && rows.contains(where: {
                $0.parent == row.parent && $0.code != row.code && trimmedName($0).lowercased() == name.lowercased()
            }) {
                return "There is more than one \(row.parent == nil ? "asset type" : "sub asset type") named \(name)."
            }
        }
        if let doubled = rows.first(where: { row in
            row.parent == nil && !row.isBlank && subRows(of: row.code).contains { !$0.isBlank }
        }) {
            return "\(doubled.name) has amounts of its own and of its sub asset types. Clear one of them."
        }
        if let invalid = rows.first(where: { !$0.isBlank && (amount($0.invested) == nil || amount($0.value) == nil) }) {
            return "\(invalid.name): enter both amounts as numbers of 0 or more, with at most two decimals."
        }
        return nil
    }

    private func request() -> PortfolioMonthRequest {
        let changed = rows.filter { trimmedName($0) != $0.savedName || $0.isHidden != $0.savedHidden }
        let entries = rows.compactMap { row -> PortfolioEntry? in
            guard let invested = amount(row.invested), let value = amount(row.value) else { return nil }
            return PortfolioEntry(assetType: row.parent ?? row.code, subAssetType: row.parent == nil ? nil : row.code,
                                  investedAmount: invested, currentValue: value)
        }
        return PortfolioMonthRequest(
            entries: entries,
            assetTypes: changed.filter { $0.parent == nil }
                .map { PortfolioAssetType(assetType: $0.code, name: trimmedName($0), hidden: $0.isHidden) },
            subAssetTypes: changed.compactMap { row in
                row.parent.map { PortfolioSubAssetType(subAssetType: row.code, assetType: $0, name: trimmedName(row), hidden: row.isHidden) }
            })
    }

    private func retypedHeldTypes() -> [String] {
        func total(_ list: [EntryRow], _ code: String) -> [Decimal]? {
            guard let row = list.first(where: { $0.code == code }) else { return nil }
            let parts = (row.isBlank ? list.filter { $0.parent == code } : [row]).filter { !$0.isBlank }
            guard !parts.isEmpty else { return nil }
            return [parts.reduce(Decimal(0)) { $0 + (amount($1.invested) ?? 0) },
                    parts.reduce(Decimal(0)) { $0 + (amount($1.value) ?? 0) }]
        }
        return HeldAssetType.allCases.map(\.rawValue).filter { code in
            guard let now = total(rows, code) else { return false }
            return now != total(loaded, code)
        }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

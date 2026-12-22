import Foundation
import Observation

/// A CSV import of watchlists (everyone) or of ETF types (admin only): the file is read, checked for size, sent, and the answer
/// is shown as one sentence.
@MainActor @Observable
public final class CsvImportViewModel {
    public enum Kind: Sendable { case watchlists, etfTypes }

    public let kind: Kind
    public let market: WatchlistMarket
    public private(set) var isWorking = false
    public private(set) var result: String?
    public private(set) var error: String?
    private let service: any ImportServicing

    public init(kind: Kind, market: WatchlistMarket, service: any ImportServicing) {
        self.kind = kind
        self.market = market
        self.service = service
    }

    public var title: String { kind == .watchlists ? "Import watchlists" : "Import ETF types" }

    public var explanation: String {
        switch kind {
        case .watchlists:
            "Choose a CSV file: each column is one list, with its name in the first row and the ticker symbols below. A column named like one of your lists adds its new symbols there; other columns make new lists. Nothing is deleted and symbols you already have are skipped."
        case .etfTypes:
            "Choose a CSV file: each column is one ETF type, with its name in the first row and the ETF symbols below. Types and ETFs that exist are kept; new ones are added."
        }
    }

    public func run(fileName: String, contents: Data) async {
        guard !isWorking else { return }
        result = nil
        error = nil
        guard !contents.isEmpty else {
            error = "The file is empty."
            return
        }
        guard contents.count <= ImportService.maximumBytes else {
            error = "The file is too large. Use a file under 2 MB."
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            switch kind {
            case .watchlists:
                result = try await service.importWatchlists(market: market, fileName: fileName, contents: contents).summary
            case .etfTypes:
                result = try await service.importEtfTypes(market: market, fileName: fileName, contents: contents).summary
            }
        } catch is CancellationError {
            return
        } catch {
            self.error = "The import failed. " + userMessage(error)
        }
    }

    /// The reason a file could not be read (the picker's own error), shown like any other.
    public func fail(_ reason: String) {
        result = nil
        error = "The file could not be read. " + reason
    }
}

/// Which columns the phone shows beside each stock, and in which order. The choice is the web table's, saved for the account.
@MainActor @Observable
public final class ColumnChooserViewModel {
    /// The chosen keys in order.
    public private(set) var chosen: [String] = WatchlistColumn.defaultKeys
    public private(set) var isLoaded = false
    public private(set) var isSaving = false
    public private(set) var error: String?
    private var saved: [String] = WatchlistColumn.defaultKeys
    private let service: any ColumnPreferencesServicing

    public init(service: any ColumnPreferencesServicing) {
        self.service = service
    }

    public var hasChanges: Bool { chosen != saved }

    public func load() async {
        error = nil
        do {
            saved = try await service.columns()
            chosen = saved
            isLoaded = true
        } catch is CancellationError {
            return
        } catch {
            self.error = "Your columns could not be loaded. " + userMessage(error)
        }
    }

    public func isChosen(_ key: String) -> Bool { chosen.contains(key) }

    public func toggle(_ key: String) {
        if let index = chosen.firstIndex(of: key) {
            chosen.remove(at: index)
        } else {
            chosen.append(key)
        }
    }

    public func move(from source: IndexSet, to destination: Int) {
        chosen = ListOrder.moved(chosen, from: source, to: destination)
    }

    public func reset() { chosen = WatchlistColumn.defaultKeys }

    /// True when saved; an empty choice is refused because a table with no columns shows nothing.
    public func save() async -> Bool {
        guard !chosen.isEmpty else {
            error = "Choose at least one column."
            return false
        }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            saved = try await service.save(chosen)
            chosen = saved
            return true
        } catch is CancellationError {
            return false
        } catch {
            self.error = "Your columns could not be saved. " + userMessage(error)
            return false
        }
    }
}

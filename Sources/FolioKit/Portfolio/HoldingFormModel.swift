import Foundation
import Observation

/// Adds a holding (pick a symbol first) or changes the quantity, average cost and sector of one.
@MainActor @Observable
public final class HoldingFormModel {
    public var query = ""
    public private(set) var matches: [SymbolMatch] = []
    public private(set) var searchNote: String?
    public private(set) var choice: SymbolMatch?
    public var quantity = ""
    public var averageCost = ""
    /// Empty for none.
    public var sector = ""
    public private(set) var sectorNames: [String] = []
    /// What the look-up of the picked stock's sector found, or that it is running.
    public private(set) var sectorNote: String?
    public private(set) var isFindingSector = false
    private var suggested: [String] = []
    /// The figures as the form opened with them.
    private var opened: [String] = []
    public private(set) var isSaving = false
    public private(set) var error: String?

    public let market: WatchlistMarket
    public let holding: StockHolding?
    private let service: any PortfolioServicing
    private let symbols: any SymbolSearchServicing
    private let sectors: any SectorsServicing
    private let finder: (any HoldingSectorFinding)?
    private let decimalSeparator: String

    public init(service: any PortfolioServicing, symbols: any SymbolSearchServicing, sectors: any SectorsServicing,
                finder: (any HoldingSectorFinding)? = nil, market: WatchlistMarket, holding: StockHolding? = nil,
                preset: SymbolMatch? = nil,
                decimalSeparator: String = Locale.current.decimalSeparator ?? ".") {
        self.service = service
        self.symbols = symbols
        self.sectors = sectors
        self.finder = finder
        choice = preset
        self.market = market
        self.holding = holding
        self.decimalSeparator = decimalSeparator
        if let holding {
            choice = SymbolMatch(symbol: holding.symbol, name: holding.name, assetType: holding.assetType)
            quantity = holding.quantity.map { Self.text($0, decimalSeparator) } ?? ""
            averageCost = Self.text(holding.averageCost, decimalSeparator)
            sector = holding.sector ?? ""
        }
        opened = typed
    }

    /// The sector of a new holding is suggested, not typed.
    private var typed: [String] { [quantity, averageCost, holding == nil ? "" : sector] }
    /// Something was typed that closing the form would lose.
    public var hasChanges: Bool { typed != opened }

    /// The suggested ones first. Includes a saved sector that is not in the list, so that editing does not drop it.
    public var sectorChoices: [String] {
        let names = suggested + sectorNames.filter { !suggested.contains($0) }
        return sector.isEmpty || names.contains(sector) ? names : [sector] + names
    }

    /// Fills in the sector of the picked stock of a new holding, unless one was picked. Call when `choice` changes.
    public func suggestSector() async {
        guard holding == nil, let finder, let asked = choice else { return }
        suggested = []
        isFindingSector = true
        sectorNote = "Looking up the sector…"
        let found = try? await finder.sectors(of: asked, market: market)
        guard asked == choice else { return }
        isFindingSector = false
        suggested = found ?? []
        if let first = suggested.first {
            sectorNote = nil
            if sector.isEmpty { sector = first }
        } else {
            sectorNote = found == nil ? "The sector of \(asked.symbol) could not be looked up. Pick one from the list."
                : "No sector is saved for \(asked.symbol). Pick one from the list."
        }
    }

    public func loadSectors() async {
        let list = try? await sectors.listSectors(market: market == .us ? .us : .india)
        sectorNames = (list?.map(\.name) ?? []).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Call after `query` changes; an answer for an older query is dropped.
    public func search() async {
        let asked = query.trimmingCharacters(in: .whitespaces)
        guard !asked.isEmpty else {
            matches = []
            searchNote = nil
            return
        }
        do {
            let found = try await symbols.search(market: market, query: asked)
            guard asked == query.trimmingCharacters(in: .whitespaces), !Task.isCancelled else { return }
            matches = found
            searchNote = found.isEmpty ? "No symbols match “\(asked)”." : nil
        } catch is CancellationError {
            return
        } catch {
            matches = []
            searchNote = "Symbol search is not available right now."
        }
    }

    public func choose(_ match: SymbolMatch?) {
        // A sector filled in for another stock does not fit this one.
        if holding == nil, choice != nil { sector = "" }
        choice = match
        suggested = []
        sectorNote = nil
        isFindingSector = false
        error = nil
    }

    /// True when saved.
    public func save() async -> Bool {
        guard !isSaving else { return false }
        guard let choice else { return fail("Pick a stock or ETF from the search results.") }
        let typedQuantity = quantity.trimmingCharacters(in: .whitespaces)
        let count = typedQuantity.isEmpty ? nil
            : AmountInput.parse(typedQuantity, integerDigits: 12, fractionDigits: 8, decimalSeparator: decimalSeparator)
        if !typedQuantity.isEmpty && (count ?? 0) <= 0 {
            return fail("Quantity must be a number above 0, with at most 8 decimals, or blank.")
        }
        guard let cost = AmountInput.parse(averageCost, integerDigits: 12, fractionDigits: 6, decimalSeparator: decimalSeparator) else {
            return fail("Average buy price must be a number of 0 or more, with at most 6 decimals.")
        }
        error = nil
        isSaving = true
        defer { isSaving = false }
        let picked = sector.isEmpty ? nil : sector
        do {
            if let holding {
                try await service.updateHolding(market: market, id: holding.id,
                                                position: HoldingPosition(quantity: count, averageCost: cost, sector: picked))
            } else {
                try await service.createHolding(market: market, holding: NewHolding(
                    symbol: choice.symbol, name: choice.name, assetType: choice.assetType,
                    quantity: count, averageCost: cost, sector: picked))
            }
            return true
        } catch {
            return fail((error as? APIError)?.userMessage ?? error.localizedDescription)
        }
    }

    private func fail(_ message: String) -> Bool {
        error = message
        return false
    }

    private static func text(_ value: Double, _ separator: String) -> String {
        AmountInput.text(Decimal(string: "\(value)") ?? Decimal(value), decimalSeparator: separator)
    }
}

extension HoldingFormModel: Identifiable {}

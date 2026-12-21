import Foundation
import Observation

/// The stock screener: the filters, the saved screens of those filters, and asking a provider for a new one.
@MainActor @Observable
public final class ScreenerViewModel {
    public private(set) var sectors: [ResearchSector] = []
    public private(set) var industries: [ResearchSector] = []
    public private(set) var results: [ScreenerResult] = []
    public private(set) var isScreening = false
    /// True while the saved screens of the filters are being read.
    public private(set) var isLoadingSaved = false
    /// Why the last request gave nothing, or a hint about the filters.
    public private(set) var message: String?
    public var provider: String?
    public private(set) var filters: ScreenerFilters

    private let service: any ScreenerServicing
    private var savedTask: Task<Void, Never>?

    public init(service: any ScreenerServicing, market: ResearchMarket = .us) {
        self.service = service
        filters = ScreenerFilters(market: market)
    }

    /// The screen of the chosen provider, else the first one.
    public var shown: ScreenerResult? { results.first { $0.provider == provider } ?? results.first }

    public func load() async {
        await loadSectors()
        await refreshSaved()
    }

    public func setMarket(_ market: ResearchMarket) async {
        guard market != filters.market else { return }
        filters.clear()
        filters.market = market
        industries = []
        results = []
        message = nil
        await load()
    }

    public func setSector(_ name: String) async {
        guard name != filters.sector else { return }
        filters.sector = name
        filters.industry = ""
        industries = []
        if let sector = sectors.first(where: { $0.name == name }) {
            do {
                industries = try await service.industries(sectorID: sector.id, market: filters.market)
            } catch {
                message = "The industry list could not be loaded. \(Self.message(error))"
            }
        }
        await refreshSaved()
    }

    public func setIndustry(_ name: String) async {
        filters.industry = name
        await refreshSaved()
    }

    public func setChoice(_ value: String, for field: ScreenerChoice.Field) async {
        filters.set(value, for: field)
        await refreshSaved()
    }

    /// The search box does not read saved screens on every key; the person asks with Find stocks.
    public func setIdea(_ text: String) {
        filters.idea = ScreenerFilters.cleanIdea(text)
    }

    public func clearFilters() async {
        filters.clear()
        industries = []
        await refreshSaved()
    }

    /// Reads the saved screens of the current filters; never uses AI quota.
    public func refreshSaved() async {
        savedTask?.cancel()
        let asked = filters
        let task = Task { [service] in
            do {
                let saved = try await service.saved(asked)
                guard !Task.isCancelled, asked == filters else { return }
                results = saved
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, asked == filters else { return }
                message = Self.message(error)
            }
        }
        savedTask = task
        isLoadingSaved = true
        await task.value
        if savedTask == task { isLoadingSaved = false }
    }

    /// Asks a provider for stocks that fit the filters. Uses its quota and can take up to about two minutes.
    public func screen(_ choice: AIProviderChoice) async {
        guard !isScreening else { return }
        isScreening = true
        message = nil
        let asked = filters
        defer { isScreening = false }
        do {
            let made = try await service.screen(asked, choice: choice)
            guard asked == filters else { return }
            results = results.filter { $0.provider != made.provider } + [made]
            provider = made.provider
        } catch is CancellationError {
            return
        } catch {
            message = Self.message(error)
        }
    }

    private func loadSectors() async {
        do {
            sectors = try await service.sectors(market: filters.market)
        } catch {
            sectors = []
            message = "The sector list could not be loaded, so only \"Any sector\" is offered. \(Self.message(error))"
        }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

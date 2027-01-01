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
    public private(set) var filters: ScreenerFilters { didSet { store?.save(filters) } }

    /// The filters the results belong to; others for a moment after a filter or the free words were changed.
    private var listedFor: ScreenerFilters?

    /// The filters saved under a name, by name.
    public private(set) var presets: [ScreenerPreset] = []

    private let service: any ScreenerServicing
    private let store: (any ScreenerFilterStoring)?
    private var savedTask: Task<Void, Never>?

    public init(service: any ScreenerServicing, market: ResearchMarket = .us, store: (any ScreenerFilterStoring)? = nil) {
        self.service = service
        self.store = store
        filters = store?.load() ?? ScreenerFilters(market: market)
        presets = store?.loadPresets() ?? []
    }

    /// The newest screen of the filters.
    public var shown: ScreenerResult? { AIAnswers.latest(results, generatedAt: \.generatedAt) }

    /// True when the AI already answered these filters today: then only an admin can ask again.
    public func isBlocked(isAdmin: Bool) -> Bool {
        listedFor == filters && AIAnswers.fetchBlock(generatedAt: shown?.generatedAt, isAdmin: isAdmin) != nil
    }

    public func load() async {
        await loadSectors()
        // Filters kept from the last time may name a sector whose industries are not loaded yet.
        if !filters.sector.isEmpty, industries.isEmpty { await loadIndustries() }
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
        await loadIndustries()
        await refreshSaved()
    }

    private func loadIndustries() async {
        guard let sector = sectors.first(where: { $0.name == filters.sector }) else { return }
        do {
            industries = try await service.industries(sectorID: sector.id, market: filters.market)
        } catch {
            message = "The industry list could not be loaded. \(Self.message(error))"
        }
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

    // MARK: Named filters

    /// Keeps the filters under a name; the same name again (in any case) replaces what it held. False without a name or a filter.
    @discardableResult
    public func savePreset(named text: String) -> Bool {
        let name = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ScreenerPreset.nameLimit))
        guard !name.isEmpty, filters.chosenCount > 0 else { return false }
        let preset = ScreenerPreset(name: name, filters: filters)
        presets = (presets.filter { $0.id != preset.id } + [preset])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        store?.savePresets(presets)
        return true
    }

    public func deletePreset(_ preset: ScreenerPreset) {
        presets.removeAll { $0.id == preset.id }
        store?.savePresets(presets)
    }

    /// Chooses the filters of a preset, also of the other market, and shows their saved screen.
    public func apply(_ preset: ScreenerPreset) async {
        let isOtherMarket = preset.filters.market != filters.market
        filters = preset.filters
        industries = []
        results = []
        message = nil
        if isOtherMarket || sectors.isEmpty { await loadSectors() }
        await loadIndustries()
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
                listedFor = asked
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

    /// Asks the AI for stocks that fit the filters. Uses the providers' quota and can take up to about two minutes. When the saved
    /// screens of the filters were not read yet (free words), it reads them first and shows one of today instead of asking.
    public func screen(isAdmin: Bool = false) async {
        guard !isScreening, !isBlocked(isAdmin: isAdmin) else { return }
        isScreening = true
        message = nil
        let asked = filters
        defer { isScreening = false }
        do {
            if !isAdmin, listedFor != asked, let saved = try? await service.saved(asked), asked == filters {
                results = saved
                listedFor = asked
                if isBlocked(isAdmin: false) { return }
            }
            let made = try await service.screen(asked)
            guard asked == filters else { return }
            results = [made]
            listedFor = asked
        } catch is CancellationError {
            return
        } catch {
            message = AIAnswers.withoutProviderNames(Self.message(error))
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

import Foundation
import Observation

/// The Mutual Funds screen: the types with their categories, the favorites, and a search over every fund.
@MainActor @Observable
public final class MutualFundsViewModel {
    public enum State: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var catalog = FundGroups()
    public private(set) var preferences = FundPreferences()
    public private(set) var favoriteFunds: [FundRow] = []
    public private(set) var matches: [FundRow] = []
    public private(set) var searchNote: String?
    public private(set) var message: String?
    public var query = ""

    private var saving: Set<String> = []
    public let service: any MutualFundServicing

    public init(service: any MutualFundServicing) {
        self.service = service
    }

    /// Each type's categories in the user's saved order; categories not in it follow as the catalog has them.
    public var groups: [FundGroup] {
        let place = Dictionary(preferences.categoryOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return catalog.groups.map { group in
            let ordered = group.categories.enumerated().sorted {
                (place[$0.element.key] ?? Int.max, $0.offset) < (place[$1.element.key] ?? Int.max, $1.offset)
            }
            return FundGroup(name: group.name, categories: ordered.map(\.element))
        }
    }

    public var favoriteCategories: [FundCategory] {
        let all = Dictionary(catalog.groups.flatMap(\.categories).map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        return preferences.favoriteCategories.compactMap { all[$0] }
    }

    public func isFavorite(category: FundCategory) -> Bool { preferences.favoriteCategories.contains(category.key) }
    public func isFavorite(fund code: String) -> Bool { preferences.favoriteFunds.contains(code) }

    public func load() async {
        if catalog.groups.isEmpty { state = .loading }
        do {
            catalog = try await service.groups()
            state = .loaded
        } catch is CancellationError {
            state = catalog.groups.isEmpty ? .idle : .loaded
            return
        } catch {
            state = .failed(Self.message(error))
            return
        }
        // Favorites can fail on their own; the catalog stays usable.
        do {
            preferences = try await service.preferences()
            await loadFavoriteFunds()
        } catch is CancellationError {
            return
        } catch {
            message = "Your favorites could not be loaded. " + Self.message(error)
        }
    }

    /// Call after `query` changes; an answer for an older query is dropped.
    public func search() async {
        let asked = query.trimmingCharacters(in: .whitespaces)
        guard asked.count >= 2 else {
            matches = []
            searchNote = nil
            return
        }
        do {
            let found = try await service.funds(category: nil, query: asked, codes: [], sort: .size, page: 0)
            guard asked == query.trimmingCharacters(in: .whitespaces), !Task.isCancelled else { return }
            matches = found.funds
            searchNote = found.funds.isEmpty ? "No fund matches “\(asked)”."
                : found.total > found.funds.count ? "Showing \(found.funds.count) of \(found.total). Type more to narrow." : nil
        } catch is CancellationError {
            return
        } catch {
            matches = []
            searchNote = "Funds could not be searched."
        }
    }

    /// Moves categories within a type. The new order shows at once and is put back, with a message, if saving fails.
    public func moveCategories(in groupName: String, from source: IndexSet, to destination: Int) async {
        guard let group = groups.first(where: { $0.name == groupName }) else { return }
        let keys = group.categories.map(\.key)
        let moved = ListOrder.moved(keys, from: source, to: destination)
        guard moved != keys else { return }
        let order = groups.flatMap { $0.name == groupName ? moved : $0.categories.map(\.key) }
        let before = preferences.categoryOrder
        message = nil
        preferences.categoryOrder = order
        do {
            try await service.saveCategoryOrder(keys: order)
        } catch {
            preferences.categoryOrder = before
            message = "The order was not saved. " + Self.message(error)
        }
    }

    public func fundOrder(of category: FundCategory) -> [String] { preferences.fundOrders[category.key] ?? [] }

    /// Remembers an order that was just saved.
    public func rememberFundOrder(_ codes: [String], of category: FundCategory) { preferences.fundOrders[category.key] = codes }

    public func toggleFavorite(category: FundCategory) async {
        let wanted = !isFavorite(category: category)
        await save(key: "category \(category.key)", wanted: wanted, apply: { favorite in
            self.preferences.favoriteCategories.removeAll { $0 == category.key }
            if favorite { self.preferences.favoriteCategories.append(category.key) }
        }) { try await self.service.setCategoryFavorite(key: category.key, isFavorite: wanted) }
    }

    public func toggleFavorite(fund code: String) async {
        let wanted = !isFavorite(fund: code)
        await save(key: "fund \(code)", wanted: wanted, apply: { favorite in
            self.preferences.favoriteFunds.removeAll { $0 == code }
            if favorite { self.preferences.favoriteFunds.append(code) }
        }) { try await self.service.setFundFavorite(code: code, isFavorite: wanted) }
        await loadFavoriteFunds()
    }

    private func loadFavoriteFunds() async {
        let codes = preferences.favoriteFunds
        guard !codes.isEmpty else {
            favoriteFunds = []
            return
        }
        if let page = try? await service.funds(category: nil, query: "", codes: codes, sort: .name, page: 0) {
            favoriteFunds = page.funds
        }
    }

    /// The star shows at once and is put back if saving fails.
    private func save(key: String, wanted: Bool, apply: (Bool) -> Void, request: () async throws -> Void) async {
        guard saving.insert(key).inserted else { return }
        defer { saving.remove(key) }
        message = nil
        apply(wanted)
        do {
            try await request()
        } catch {
            apply(!wanted)
            message = "The favorite was not saved. " + Self.message(error)
        }
    }

    static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

/// The funds of one category or one fund house, a page at a time.
@MainActor @Observable
public final class FundListViewModel {
    public private(set) var funds: [FundRow] = []
    public private(set) var total = 0
    public private(set) var isLoading = false
    public private(set) var errorText: String?
    public private(set) var sort: FundSort = .size

    /// Set for a category; nil for a fund house.
    public let category: FundCategory?
    public let house: FundHouse?
    private let service: any MutualFundServicing
    private var page = 0
    private var request = 0

    public init(category: FundCategory, service: any MutualFundServicing) {
        self.category = category
        self.house = nil
        self.service = service
    }

    public init(house: FundHouse, service: any MutualFundServicing) {
        self.category = nil
        self.house = house
        self.service = service
    }

    public var title: String { category?.name ?? house?.name ?? "Funds" }

    public var hasMore: Bool { funds.count < total }

    public func load() async {
        page = 0
        await fetch(replacing: true)
    }

    public func loadMore() async {
        guard hasMore, !isLoading else { return }
        page += 1
        await fetch(replacing: false)
    }

    public func select(sort newSort: FundSort) async {
        guard newSort != sort else { return }
        sort = newSort
        funds = []
        total = 0
        await load()
    }

    private func fetch(replacing: Bool) async {
        request += 1
        let mine = request
        isLoading = true
        errorText = nil
        do {
            let answer: FundPage
            if let house {
                answer = try await service.funds(house: house.code, sort: sort, page: page)
            } else {
                answer = try await service.funds(category: category?.key, query: "", codes: [], sort: sort, page: page)
            }
            guard mine == request else { return }
            funds = replacing ? answer.funds : funds + answer.funds
            total = answer.total
        } catch is CancellationError {
            if mine == request, !replacing { page -= 1 }
        } catch {
            guard mine == request else { return }
            if !replacing { page -= 1 }
            errorText = MutualFundsViewModel.message(error)
        }
        if mine == request { isLoading = false }
    }
}

/// The funds of a category in the person's own order, which is the same on the web. Funds not in the saved order follow, largest first.
@MainActor @Observable
public final class OwnFundOrderModel {
    public private(set) var funds: [FundRow] = []
    public private(set) var isLoading = false
    public private(set) var message: String?

    private let category: FundCategory
    private let service: any MutualFundServicing

    public init(category: FundCategory, service: any MutualFundServicing) {
        self.category = category
        self.service = service
    }

    public func load(order: [String]) async {
        isLoading = funds.isEmpty
        message = nil
        defer { isLoading = false }
        do {
            let place = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
            funds = try await service.allFunds(category: category.key).enumerated().sorted {
                (place[$0.element.schemeCode] ?? Int.max, $0.offset) < (place[$1.element.schemeCode] ?? Int.max, $1.offset)
            }.map(\.element)
        } catch is CancellationError {
            return
        } catch {
            message = "The funds could not be loaded. " + MutualFundsViewModel.message(error)
        }
    }

    /// The new order shows at once and is put back, with a message, if saving fails. Answers the saved order.
    public func move(from source: IndexSet, to destination: Int) async -> [String]? {
        let before = funds
        let moved = ListOrder.moved(funds, from: source, to: destination)
        guard moved != before else { return nil }
        message = nil
        funds = moved
        let codes = moved.map(\.schemeCode)
        do {
            try await service.saveFundOrder(category: category.key, codes: codes)
            return codes
        } catch {
            funds = before
            message = "The order was not saved. " + MutualFundsViewModel.message(error)
            return nil
        }
    }
}

/// The largest funds and the fund houses, for the screen "Top funds and fund houses".
@MainActor @Observable
public final class TopFundsViewModel {
    public private(set) var funds: [FundRow] = []
    public private(set) var houses: [FundHouse] = []
    public private(set) var isLoading = false
    public private(set) var errorText: String?
    private let service: any MutualFundServicing

    public init(service: any MutualFundServicing) {
        self.service = service
    }

    public func load() async {
        isLoading = true
        errorText = nil
        defer { isLoading = false }
        do {
            async let top = service.topFunds(limit: 10)
            async let all = service.houses(limit: 30)
            (funds, houses) = try await (top, all)
        } catch is CancellationError {
            return
        } catch {
            errorText = MutualFundsViewModel.message(error)
        }
    }
}

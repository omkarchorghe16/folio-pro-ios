import Foundation
import Observation

public enum IssueFilter: String, CaseIterable, Identifiable, Sendable {
    case all, regular, sme
    public var id: String { rawValue }
    public var title: String { self == .all ? "All issues" : self == .regular ? "Mainboard" : "SME" }
}

/// The IPOs of a market by status, with favorites on top.
@MainActor @Observable
public final class IpoViewModel {
    public private(set) var market: WatchlistMarket = .us
    public private(set) var status = "expected"
    public private(set) var isLoading = false
    /// Why some or all lists could not be loaded.
    public private(set) var failures: [String] = []
    public private(set) var favoriteIDs: Set<String> = []
    public private(set) var message: String?
    public var query = ""
    public var issue: IssueFilter = .all
    public var sort: IpoSort = .own

    /// The loaded IPOs by status.
    public private(set) var lists: [String: [IpoListing]] = [:]
    private var order: [String] = []
    private var saving: Set<String> = []
    private var request = 0
    public let service: any IpoServicing

    public init(service: any IpoServicing) {
        self.service = service
    }

    public var hasLoaded: Bool { !lists.isEmpty }
    public func count(_ status: String) -> Int { lists[status]?.count ?? 0 }

    /// Every loaded IPO, in the order of the statuses.
    var all: [IpoListing] { IpoView.statuses(market).flatMap { lists[$0.status] ?? [] } }

    private var shown: [IpoListing] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        let rows = (lists[status] ?? []).filter { ipo in
            (issue == .all || ipo.issueType == issue.rawValue)
                && (text.isEmpty || [ipo.name, ipo.symbol, ipo.industry].contains { $0?.lowercased().contains(text) == true })
        }
        return sort.arrange(IpoView.arranged(rows, status: status, order: order))
    }

    public var favorites: [IpoListing] { shown.filter { favoriteIDs.contains($0.id) } }
    public var others: [IpoListing] { shown.filter { !favoriteIDs.contains($0.id) } }

    /// The order can change only while the whole list of the status is shown, as in the web app.
    public var canReorder: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty && issue == .all && sort == .own && failures.isEmpty }

    /// Moves rows within the favorites or within the others. The new order shows at once and is put back if saving fails.
    public func move(favorites inFavorites: Bool, from source: IndexSet, to destination: Int) async {
        guard canReorder else { return }
        let section = (inFavorites ? favorites : others).map(\.id)
        let moved = ListOrder.moved(section, from: source, to: destination)
        guard moved != section else { return }
        let otherSection = (inFavorites ? others : favorites).map(\.id)
        let first = inFavorites ? moved : otherSection, second = inFavorites ? otherSection : moved
        let shownIDs = Set(section + otherSection)
        let before = order
        let asked = market
        let ids = first + second + order.filter { !shownIDs.contains($0) }
        message = nil
        order = ids
        do {
            try await service.saveOrder(market: asked, ids: ids)
        } catch {
            if asked == market { order = before }
            message = "The order was not saved. " + Self.message(error)
        }
    }

    public func select(market newMarket: WatchlistMarket) async {
        guard newMarket != market else { return }
        market = newMarket
        status = IpoView.statuses(newMarket)[0].status
        lists = [:]
        order = []
        favoriteIDs = []
        query = ""
        issue = .all
        sort = .own
        await load()
    }

    public func select(status newStatus: String) { status = newStatus }

    public func load() async {
        request += 1
        let mine = request
        let market = market
        isLoading = true
        failures = []
        message = nil

        var loaded: [String: [IpoListing]] = [:]
        var failed: [String] = []
        let statuses = IpoView.statuses(market)
        if market == .us {
            do {
                let rows = try await service.listings(market: .us, status: "")
                for item in statuses { loaded[item.status] = rows.filter { $0.status == item.status } }
            } catch {
                failed = ["The US IPOs could not be loaded. " + Self.message(error)]
            }
        } else {
            // Each status is its own request and can fail on its own.
            for item in statuses {
                do {
                    loaded[item.status] = try await service.listings(market: .india, status: item.status)
                } catch {
                    failed.append("The \(item.label.lowercased()) IPOs could not be loaded.")
                }
            }
        }
        var favorites: [String] = []
        var saved: [String] = []
        var preferenceFailure: String?
        do {
            favorites = try await service.favorites(market: market)
            saved = try await service.order(market: market)
        } catch {
            preferenceFailure = "Your favorites could not be loaded. " + Self.message(error)
        }
        guard mine == request, !Task.isCancelled else {
            if mine == request { isLoading = false }
            return
        }
        lists = loaded
        failures = failed
        favoriteIDs = Set(favorites)
        order = saved
        message = preferenceFailure
        isLoading = false
        // Open on a status that has IPOs.
        if count(status) == 0, let first = statuses.first(where: { count($0.status) > 0 }) { status = first.status }
    }

    /// The star shows at once and is put back if saving fails.
    public func toggleFavorite(_ ipo: IpoListing) async {
        guard saving.insert(ipo.id).inserted else { return }
        defer { saving.remove(ipo.id) }
        message = nil
        let asked = market
        let wanted = !favoriteIDs.contains(ipo.id)
        mark(ipo.id, wanted)
        do {
            try await service.setFavorite(market: asked, id: ipo.id, isFavorite: wanted)
        } catch {
            if asked == market { mark(ipo.id, !wanted) }
            message = "The favorite was not saved. " + Self.message(error)
        }
    }

    private func mark(_ id: String, _ favorite: Bool) {
        if favorite { favoriteIDs.insert(id) } else { favoriteIDs.remove(id) }
    }

    private static func message(_ error: any Error) -> String {
        (error as? APIError)?.userMessage ?? error.localizedDescription
    }
}

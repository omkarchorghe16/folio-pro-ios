import Foundation

/// A saved analysis an overview lists: how its row is called and what a tap opens.
public struct OverviewAnalysis: Equatable, Identifiable, Sendable {
    public let analysis: LatestAnalysis
    public let title: String
    public let subject: AnalysisSubject

    public var id: String { "\(analysis.kind.rawValue):\(analysis.key)" }

    public init(analysis: LatestAnalysis, title: String, subject: AnalysisSubject) {
        self.analysis = analysis
        self.title = title
        self.subject = subject
    }
}

/// The largest changes of one trading day. The rules are those of the web app's `etf-landing.ts`; change both.
public struct PriceMovers: Equatable, Sendable {
    public static let shown = 5

    /// The trading day the movers are of; nil without prices.
    public let day: String?
    public let risers: [SavedPrice]
    public let fallers: [SavedPrice]

    /// Takes the day most of the prices are of, the newer one when two are as common. Prices of other days are left out,
    /// because changes of different days cannot be compared.
    public init(_ prices: [SavedPrice]) {
        let counts: [String: Int] = Dictionary(grouping: prices, by: \.priceDate).mapValues(\.count)
        let best = counts.max { (first, second) -> Bool in
            first.value != second.value ? first.value < second.value : first.key < second.key
        }
        day = best?.key
        let changed: [(price: SavedPrice, change: Double)] = prices.compactMap { price in
            guard price.priceDate == best?.key, let change = price.changePercentage else { return nil }
            return (price, change)
        }
        let up = changed.filter { $0.change > 0 }.sorted { $0.change > $1.change }
        let down = changed.filter { $0.change < 0 }.sorted { $0.change < $1.change }
        risers = up.prefix(Self.shown).map(\.price)
        fallers = down.prefix(Self.shown).map(\.price)
    }
}

public struct IpoCard: Equatable, Identifiable, Sendable {
    public let heading: String
    public let ipos: [IpoListing]
    public var id: String { heading }
}

extension IpoView {
    /// The parts of the IPO overview, each at most six long; a part without an IPO is left out. As the web app's `ipo-landing.ts`.
    public static func cards(_ market: WatchlistMarket, lists: [String: [IpoListing]], today: Date = .now) -> [IpoCard] {
        func sorted(_ ipos: [IpoListing], by dayOf: (IpoListing) -> String?, newestFirst: Bool = false) -> [IpoListing] {
            // One without a day comes last.
            let dated: [(ipo: IpoListing, day: Date)] = ipos.map { ($0, day(dayOf($0)) ?? (newestFirst ? .distantPast : .distantFuture)) }
            return dated.sorted { newestFirst ? $0.day > $1.day : $0.day < $1.day }.map(\.ipo)
        }
        let start = Calendar.current.startOfDay(for: today)
        let open = lists["open"] ?? []
        // The calendar keeps an IPO as expected after its day has passed; that is not coming next.
        let coming = sorted(lists[market == .us ? "expected" : "upcoming"] ?? [], by: \.date).filter { (day($0.date) ?? start) >= start }
        let sized: [IpoListing] = (open + coming).filter { ($0.offerSize ?? 0) > 0 }
        let biggest = sized.sorted { ($0.offerSize ?? 0) > ($1.offerSize ?? 0) }
        let done = sorted(lists[market == .us ? "priced" : "listed"] ?? [], by: \.date, newestFirst: true)
        var cards: [(String, [IpoListing])] = []
        if market == .india { cards.append(("Open now, closing soonest first", sorted(open, by: \.endDate))) }
        cards.append(("Coming next", coming))
        cards.append((market == .india ? "Biggest open and coming" : "Biggest coming", biggest))
        cards.append((market == .us ? "Recently priced" : "Recently listed", done))
        return cards.filter { !$0.1.isEmpty }.map { IpoCard(heading: $0.0, ipos: Array($0.1.prefix(6))) }
    }
}

// What each page makes of the analyses: one it no longer lists cannot be opened, so it gives nil and is left out.

extension EtfViewModel {
    /// The ETFs of a type, listed while the type has no analysis.
    public func related(to subject: AnalysisSubject) -> [AnalysisSubject] {
        guard case let .etfType(name, _, _) = subject,
              let type = catalog.categories.first(where: { $0.kind == "TYPE" && $0.name == name }) else { return [] }
        return etfs(in: type).map { self.subject(of: $0) }
    }

    public func subject(of etf: Etf) -> AnalysisSubject {
        .etf(StockRef(market: market, symbol: etf.symbol, name: etf.name ?? etf.symbol), types: typeNames(of: etf))
    }

    public func subject(of type: EtfGroup) -> AnalysisSubject {
        .etfType(name: type.name, market: market, symbols: etfs(in: type).map(\.symbol))
    }

    public func overview(_ analysis: LatestAnalysis) -> OverviewAnalysis? {
        switch analysis.kind {
        case .etf:
            guard let etf = catalog.etfs.first(where: { $0.symbol == analysis.key }) else { return nil }
            let title = etf.name.map { "\(etf.symbol) · \($0)" } ?? etf.symbol
            return OverviewAnalysis(analysis: analysis, title: title, subject: subject(of: etf))
        case .etfType:
            let types = catalog.categories.filter { $0.kind == "TYPE" }
            guard let type = types.first(where: { $0.name.lowercased() == analysis.key.lowercased() }) else { return nil }
            return OverviewAnalysis(analysis: analysis, title: type.name, subject: subject(of: type))
        default: return nil
        }
    }
}

extension CryptoViewModel {
    /// The coins of a group, listed while the group has no analysis.
    public func related(to subject: AnalysisSubject) -> [AnalysisSubject] {
        guard case let .coinGroup(name, _) = subject, let group = catalog.categories.first(where: { $0.name == name }) else { return [] }
        return coins(in: group).map { self.subject(of: $0) }
    }

    public func subject(of coin: CryptoCoin) -> AnalysisSubject { .coin(name: coin.title, symbol: coin.symbol) }

    public func subject(of group: CryptoGroup) -> AnalysisSubject { .coinGroup(name: group.name, symbols: coins(in: group).map(\.symbol)) }

    public func overview(_ analysis: LatestAnalysis) -> OverviewAnalysis? {
        switch analysis.kind {
        case .coin:
            guard let coin = catalog.coins.first(where: { $0.symbol.uppercased() == analysis.key.uppercased() }) else { return nil }
            let title = coin.title == coin.symbol ? coin.symbol : "\(coin.symbol) · \(coin.title)"
            return OverviewAnalysis(analysis: analysis, title: title, subject: subject(of: coin))
        case .group:
            guard let group = catalog.categories.first(where: { $0.name.lowercased() == analysis.key.lowercased() }) else { return nil }
            return OverviewAnalysis(analysis: analysis, title: group.name, subject: subject(of: group))
        default: return nil
        }
    }
}

extension IpoViewModel {
    /// The favorites of every status, in the order of the statuses.
    public var allFavorites: [IpoListing] { all.filter { favoriteIDs.contains($0.id) } }

    public func overview(_ analysis: LatestAnalysis) -> OverviewAnalysis? {
        guard analysis.kind == .ipo, let ipo = all.first(where: { $0.id == analysis.key }) else { return nil }
        return OverviewAnalysis(analysis: analysis, title: ipo.name, subject: .ipo(market: market, id: ipo.id, name: ipo.name))
    }
}

extension SectorsViewModel {
    public var favorites: [ResearchSector] { arranged.filter { favoriteIDs.contains($0.id) } }
    public var notAnalysed: [ResearchSector] { arranged.filter { !$0.hasSavedAnalysis } }

    public func subject(of sector: ResearchSector) -> AnalysisSubject { .sector(id: sector.id, name: sector.name, market: market) }

    public func overview(_ analysis: LatestAnalysis) -> OverviewAnalysis? {
        guard let id = Int(analysis.key), let name = analysis.name else { return nil }
        switch analysis.kind {
        case .sector:
            return OverviewAnalysis(analysis: analysis, title: name, subject: .sector(id: id, name: name, market: market))
        case .industry:
            guard let sector = analysis.sectorId else { return nil }
            let title = [analysis.sectorName, name].compactMap { $0 }.joined(separator: " › ")
            return OverviewAnalysis(analysis: analysis, title: title, subject: .industry(id: id, sectorID: sector, name: name, market: market))
        default: return nil
        }
    }
}

extension AnalysisSubject {
    /// What the subject is, for a sentence such as "No analysis is saved for this ETF type yet".
    public var kindName: String {
        switch self {
        case .stock: "stock"
        case .sector: "sector"
        case .industry: "industry"
        case .etf: "ETF"
        case .etfType: "ETF type"
        case .coin: "coin"
        case .coinGroup: "group"
        case .fund: "fund"
        case .fundCategory: "category"
        case .ipo: "IPO"
        }
    }
}

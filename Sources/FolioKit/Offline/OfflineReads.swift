import Foundation

/// The reads the screens make, asked for once so that their answers are on the phone. Only reads: nothing is changed on the
/// server and no AI provider is asked. It uses the screens' own services, so that the saved answers are the ones they look for.
/// Prices are asked for without `details`: the answer holds the saved ratios and company facts all the same, and the server does not
/// spend its data providers' small daily limits on refreshing those of every stock.
@MainActor
public struct OfflineReads {
    typealias Read = @Sendable () async throws -> Void

    struct Step {
        let title: String
        /// Finds the reads of the step; what it asks for itself is saved too.
        let reads: @Sendable () async throws -> [Read]
    }

    private let client: APIClient
    private let userID: Int
    private let isAdmin: Bool
    private let switches: PageSwitches
    private let now: Date

    init(client: APIClient, userID: Int, isAdmin: Bool, switches: PageSwitches, now: Date = Date()) {
        self.client = client
        self.userID = userID
        self.isAdmin = isAdmin
        self.switches = switches
        self.now = now
    }

    /// Whether the server answers at all.
    nonisolated func serverAnswers() async -> Bool {
        let client = client
        return (try? await Deadline.first(within: 8) { try await client.getText(path: "/healthz") }) != nil
    }

    var steps: [Step] {
        var steps = [general]
        if switches.isOn("portfolio") { steps += [portfolio, ownFunds] }
        let markets = switches.watchlistMarkets()
        if !markets.isEmpty { steps.append(watchlists(markets)) }
        if switches.isOn("sectors") { steps.append(sectors) }
        if switches.isOn("etfs") { steps.append(etfs) }
        if switches.isOn("crypto") { steps.append(crypto) }
        if switches.isOn("mutual-funds") { steps.append(funds) }
        if switches.isOn("ipo") { steps.append(ipos) }
        if switches.isOn("notes") { steps.append(notes) }
        if isAdmin { steps.append(admin) }
        return steps
    }

    private var general: Step {
        let client = client
        return Step(title: "Settings") {
            [{ _ = try await FeaturesService(client: client).features() }, { _ = try await SiteService(client: client).site() }]
        }
    }

    private var portfolio: Step {
        let service = PortfolioService(client: client, userID: userID)
        let prices = MarketDataService(client: client)
        let month = EntryFormModel.month(of: now)
        return Step(title: "Portfolio") {
            var reads: [Read] = []
            for market in WatchlistMarket.allCases {
                reads.append { _ = try await service.summary(market: market) }
                reads.append { _ = try await service.manualAssetTypes(market: market) }
                reads.append { _ = try await service.month(market: market, month: month) }
                reads.append {
                    let symbols = try await service.holdings(market: market).map(\.symbol)
                    for part in symbols.parts(of: 50) { _ = try await prices.quotes(market: market, symbols: part, details: false) }
                }
            }
            return reads
        }
    }

    private func watchlists(_ markets: [WatchlistMarket]) -> Step {
        let service = WatchlistsService(client: client, userID: userID)
        let columns = ColumnPreferencesService(client: client, userID: userID)
        let prices = MarketDataService(client: client)
        let analyses = AnalysisService(client: client)
        return Step(title: "Watchlists and stock analyses") {
            var reads: [Read] = [{ _ = try await columns.columns() }]
            for market in markets {
                let items = try await service.watchlists(market: market).flatMap(\.items)
                let symbols = Array(Set(items.map { WatchlistSymbol.normalized($0.symbol, market: market) })).sorted()
                for part in symbols.parts(of: 50) {
                    reads.append { _ = try await prices.quotes(market: market, symbols: part, details: false) }
                }
                for symbol in symbols {
                    reads.append { _ = try await analyses.saved(.stock(StockRef(market: market, symbol: symbol, name: symbol))) }
                }
            }
            return reads
        }
    }

    private var sectors: Step {
        let service = SectorsService(client: client, userID: userID)
        let overview = OverviewService(client: client)
        let analyses = AnalysisService(client: client)
        return Step(title: "Sectors and their analyses") {
            var reads: [Read] = []
            for market in ResearchMarket.allCases {
                reads.append { _ = try await service.favoriteSectorIDs(market: market) }
                reads.append { _ = try await service.sectorOrder(market: market) }
                reads.append { _ = try await overview.latestAnalyses(area: .sectors, market: market == .us ? .us : .india) }
                for sector in try await service.listSectors(market: market) where sector.hasSavedAnalysis {
                    reads.append { _ = try await analyses.saved(.sector(id: sector.id, name: sector.name, market: market)) }
                }
            }
            return reads
        }
    }

    private var etfs: Step {
        let service = EtfCatalogService(client: client, userID: userID)
        let overview = OverviewService(client: client)
        let prices = MarketDataService(client: client)
        let analyses = AnalysisService(client: client)
        return Step(title: "ETFs and their analyses") {
            var reads: [Read] = []
            for market in WatchlistMarket.allCases {
                let catalog = try await service.catalog(market: market)
                reads.append { _ = try await overview.latestAnalyses(area: .etfs, market: market) }
                reads.append { _ = try await overview.savedPrices(market: market, symbols: catalog.etfs.map(\.symbol)) }
                for part in catalog.etfs.map(\.symbol).parts(of: 50) {
                    reads.append { _ = try await prices.quotes(market: market, symbols: part, details: false) }
                }
                for type in catalog.categories {
                    reads.append { _ = try await analyses.saved(.etfType(name: type.name, market: market, symbols: [])) }
                }
                for etf in catalog.etfs {
                    let stock = StockRef(market: market, symbol: etf.symbol, name: etf.symbol)
                    reads.append { _ = try await analyses.saved(.etf(stock, types: [])) }
                }
            }
            return reads
        }
    }

    private var crypto: Step {
        let service = CryptoCatalogService(client: client, userID: userID)
        let overview = OverviewService(client: client)
        let analyses = AnalysisService(client: client)
        return Step(title: "Crypto and its analyses") {
            let catalog = try await service.catalog()
            var reads: [Read] = [{ _ = try await overview.latestAnalyses(area: .crypto, market: .us) }]
            for group in catalog.categories {
                reads.append { _ = try await analyses.saved(.coinGroup(name: group.name, symbols: [])) }
            }
            for coin in catalog.coins {
                reads.append { _ = try await analyses.saved(.coin(name: coin.title, symbol: coin.symbol)) }
            }
            return reads
        }
    }

    /// What the person bought and sold in mutual funds, with those funds and the NAVs of their SIPs.
    private var ownFunds: Step {
        let service = OwnFundsService(client: client, userID: userID)
        let catalog = MutualFundService(client: client, userID: userID)
        return Step(title: "Your mutual funds") {
            let purchases = try await service.purchases()
            var reads: [Read] = [{ _ = try await service.sales() }]
            for code in Set(purchases.map(\.schemeCode)) {
                reads.append { _ = try await catalog.fund(code: code) }
            }
            for query in purchases.compactMap(\.instalmentQuery) {
                reads.append { _ = try await service.instalments(query) }
            }
            return reads
        }
    }

    private var funds: Step {
        let service = MutualFundService(client: client, userID: userID)
        let analyses = AnalysisService(client: client)
        return Step(title: "Mutual funds") {
            let codes = try await service.preferences().favoriteFunds
            var reads: [Read] = [{ _ = try await service.topFunds(limit: 10) }, { _ = try await service.houses(limit: 30) }]
            if !codes.isEmpty {
                reads.append { _ = try await service.funds(category: nil, query: "", codes: codes, sort: .name, page: 0) }
            }
            for code in codes {
                reads.append { _ = try await service.fund(code: code) }
                reads.append { _ = try await analyses.saved(.fund(code: code, name: code)) }
            }
            for category in try await service.groups().groups.flatMap(\.categories) {
                reads.append { _ = try await service.funds(category: category.key, query: "", codes: [], sort: .size, page: 0) }
                reads.append { _ = try await analyses.saved(.fundCategory(key: category.key, name: category.name)) }
            }
            return reads
        }
    }

    private var ipos: Step {
        let service = IpoService(client: client, userID: userID)
        let overview = OverviewService(client: client)
        return Step(title: "IPO lists") {
            var reads: [Read] = [{ _ = try await service.listings(market: .us, status: "") }]
            for market in WatchlistMarket.allCases {
                reads.append { _ = try await service.favorites(market: market) }
                reads.append { _ = try await service.order(market: market) }
                reads.append { _ = try await overview.latestAnalyses(area: .ipos, market: market) }
            }
            for status in IpoView.statuses(.india).map(\.status) {
                reads.append { _ = try await service.listings(market: .india, status: status) }
            }
            return reads
        }
    }

    private var notes: Step {
        let service = NotesService(client: client)
        return Step(title: "Notes") { [{ _ = try await service.notes() }] }
    }

    private var admin: Step {
        let client = client
        return Step(title: "Admin") {
            let operations = AdminOperationsService(client: client)
            return [{ _ = try await operations.alerts() }, { _ = try await operations.jobs() }, { _ = try await operations.usage() },
                    { _ = try await operations.switches() }, { _ = try await AdminService(client: client).prompts() }]
        }
    }
}

extension Array {
    func parts(of size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

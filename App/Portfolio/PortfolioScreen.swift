import FolioKit
import SwiftUI

/// The Portfolio tab: an overview of both markets, or one market in detail (totals, holdings with live prices, allocation,
/// rebalance, performance and risk), with editing of the month's amounts and of the holdings.
struct PortfolioScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            if let service = environment.makePortfolioService(), let marketData = environment.makeMarketDataService(),
               let etfs = environment.makeEtfCatalogService() {
                PortfolioContent(service: service, marketData: marketData, etfs: etfs, plans: environment.makePortfolioPlanStore(),
                                 funds: environment.makeOwnFundsModel())
                    .id(environment.revision)
            } else {
                ContentUnavailableView {
                    Label("No backend address", systemImage: "network.slash")
                } description: {
                    Text("Set the address of the backend under More, Environment, or switch on demo data.")
                }
                .navigationTitle("Portfolio")
            }
        }
    }
}

private enum PortfolioMode: Hashable {
    case overview
    case market(WatchlistMarket)

    static let all: [PortfolioMode] = [.overview, .market(.us), .market(.india)]
    var title: String {
        switch self {
        case .overview: "Overview"
        case let .market(market): market.title
        }
    }
}

private struct PortfolioContent: View {
    @State private var overview: PortfolioOverviewModel
    @State private var insights: [WatchlistMarket: HoldingInsightsModel]
    @State private var mode: PortfolioMode = .overview
    @State private var amountsHidden = false
    @State private var editsEntries: PortfolioViewModel?
    @State private var opened: StockRef?
    @State private var funds: OwnFundsModel?
    @State private var showsFunds = false
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any PortfolioServicing, marketData: any MarketDataServicing, etfs: any EtfCatalogServicing, plans: any PortfolioPlanStoring,
         funds: OwnFundsModel?) {
        _funds = State(initialValue: funds)
        _overview = State(initialValue: PortfolioOverviewModel(service: service, marketData: marketData))
        _insights = State(initialValue: Dictionary(uniqueKeysWithValues: WatchlistMarket.allCases.map {
            ($0, HoldingInsightsModel(market: $0, marketData: marketData, etfs: etfs, store: plans))
        }))
    }

    var body: some View {
        Group {
            switch mode {
            case .overview: PortfolioOverviewList(overview: overview, open: { mode = .market($0) }, openStock: { opened = $0 })
            case let .market(market):
                if let insights = insights[market] {
                    MarketPortfolioList(model: overview.model(for: market), insights: insights, funds: market == .india ? funds : nil,
                                        openFunds: { showsFunds = true },
                                        onUpdate: { editsEntries = $0 }, openStock: { opened = $0 })
                        .id(market)
                }
            }
        }
        .background(Theme.background)
        .task {
            // The account's "hide amounts when the app opens" choice (Settings); the eye button still toggles it.
            if let service = environment.makePreferencesService(), let saved = try? await service.preferences() {
                if saved.hideAmounts { amountsHidden = true }
                if !environment.settings.useDemoData { environment.widget.setAmountsHidden(saved.hideAmounts) }
            }
        }
        .onChange(of: PortfolioWidgetTrigger(models: overview.markets, widget: environment.widget)) {
            guard !environment.settings.useDemoData, overview.markets.contains(where: \.isPriced) else { return }
            environment.widget.update(from: overview.markets, savedAt: environment.offline.savedAt)
        }
        .navigationTitle("Portfolio")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { StockScreen(stock: $0) }
        .navigationDestination(isPresented: $showsFunds) {
            if let funds { OwnFundsScreen(model: funds, stocks: overview.india, amountsHidden: amountsHidden) }
        }
        .toolbar {
            // In place of the title, which the tab bar already says, so the page starts with the figures.
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $mode) {
                    ForEach(PortfolioMode.all, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).frame(width: 236)
            }
            ToolbarItem(placement: .topBarLeading) {
                Button(amountsHidden ? "Show amounts" : "Hide amounts", systemImage: amountsHidden ? "eye.slash" : "eye") {
                    amountsHidden.toggle()
                }
            }
            if case let .market(market) = mode {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Update portfolio", systemImage: "square.and.pencil") { editsEntries = overview.model(for: market) }
                }
            }
        }
        .environment(\.amountsHidden, amountsHidden)
        .popup(item: $editsEntries) { model in
            EntryEditorSheet(service: model.service, market: model.market) { await model.entriesSaved(retyped: $0) }
        }
        .task { if overview.markets.allSatisfy({ $0.state == .idle }) { await overview.load() } }
    }
}

#Preview {
    PortfolioScreen().environment(AppEnvironmentModel(store: DemoSettingsStore())).preferredColorScheme(.dark)
}

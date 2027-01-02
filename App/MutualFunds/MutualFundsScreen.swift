import FolioKit
import SwiftUI

/// India's mutual funds: favorites, types with their categories, and a search over every fund.
struct MutualFundsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeMutualFundService() {
            MutualFundsContent(service: service).id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

struct FundRef: Hashable { let code: String; let name: String }

private struct MutualFundsContent: View {
    @State private var model: MutualFundsViewModel
    @State private var category: FundCategory?
    @State private var fund: FundRef?
    @State private var showsTop = false
    @State private var ownFunds: OwnFundsModel?
    @State private var stocks: PortfolioViewModel?
    @State private var showsOwn = false
    @Environment(AppEnvironmentModel.self) private var environment

    init(service: any MutualFundServicing) {
        _model = State(initialValue: MutualFundsViewModel(service: service))
    }

    var body: some View {
        content
            .background(Theme.background)
            .navigationTitle("Mutual Funds")
            .navigationBarTitleDisplayMode(.inline)
            .reorderMode(isAvailable: !model.groups.isEmpty)
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Fund name or fund house")
            .autocorrectionDisabled()
            .task(id: model.query) {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { await model.search() }
            }
            .task { if model.state == .idle { await model.load() } }
            .navigationDestination(item: $category) { FundCategoryScreen(model: model, category: $0) }
            .navigationDestination(isPresented: $showsTop) { TopFundsScreen(model: model) }
            .navigationDestination(isPresented: $showsOwn) {
                if let ownFunds { OwnFundsScreen(model: ownFunds, stocks: stocks, offersSearch: false) }
            }
            .navigationDestination(item: $fund) { FundScreen(model: model, code: $0.code, name: $0.name) }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .idle, .loading:
            ProgressView("Loading funds…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message) where model.catalog.groups.isEmpty:
            ContentUnavailableView {
                Label("Mutual funds unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.prominentButton()
            }
        default:
            list
        }
    }

    private var list: some View {
        List {
            if let message = model.message {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative)
            }
            if model.query.trimmingCharacters(in: .whitespaces).count >= 2 {
                Section("Funds") {
                    fundRows(model.matches)
                    if let note = model.searchNote { Text(note).foregroundStyle(Theme.muted) }
                }
            } else {
                Section {
                    if environment.switches.isOn("portfolio") {
                        Button("Your mutual funds", systemImage: "briefcase") {
                            ownFunds = environment.makeOwnFundsModel()
                            if let service = environment.makePortfolioService(), let marketData = environment.makeMarketDataService() {
                                stocks = PortfolioViewModel(service: service, marketData: marketData, market: .india)
                            }
                            showsOwn = ownFunds != nil
                        }
                    }
                    Button("Top funds and fund houses", systemImage: "building.columns") { showsTop = true }
                }
                .compactRow()
                if !model.favoriteFunds.isEmpty {
                    Section("Favorite funds") { fundRows(model.favoriteFunds) }
                }
                if !model.favoriteCategories.isEmpty {
                    Section("Favorite categories") { categoryRows(model.favoriteCategories) }
                }
                ForEach(model.groups) { group in
                    Section(group.name) { categoryRows(group.categories, in: group.name) }
                }
                if model.groups.isEmpty {
                    Text("No funds yet. Run the mutual fund sync under More, Admin.").foregroundStyle(Theme.muted)
                        .listRowBackground(Theme.background)
                } else if let date = model.catalog.dataAsOf {
                    Text("Latest NAV date: \(date)").font(.caption).foregroundStyle(Theme.muted)
                        .listRowBackground(Theme.background)
                }
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .refreshable { await model.load() }
    }

    private func categoryRows(_ categories: [FundCategory], in groupName: String? = nil) -> some View {
        ForEach(categories) { item in
            StarredRow(title: item.name, detail: "\(item.fundCount) \(item.fundCount == 1 ? "fund" : "funds")",
                       isOn: model.isFavorite(category: item),
                       open: { category = item }, toggle: { Task { await model.toggleFavorite(category: item) } })
        }
        .onMove(perform: groupName.map { name in
            { source, destination in Task { await model.moveCategories(in: name, from: source, to: destination) } }
        })
    }

    private func fundRows(_ funds: [FundRow]) -> some View {
        ForEach(funds) { row in
            FundListRow(row: row, model: model) { fund = FundRef(code: row.schemeCode, name: row.name) }
        }
    }
}

struct FundListRow: View {
    let row: FundRow
    let model: MutualFundsViewModel
    let open: () -> Void

    var body: some View {
        StarredRow(title: row.name, detail: detail, isOn: model.isFavorite(fund: row.schemeCode), open: open,
                   toggle: { Task { await model.toggleFavorite(fund: row.schemeCode) } })
    }

    private var detail: String {
        let returns = [("1Y", row.return1y), ("3Y", row.return3y), ("5Y", row.return5y)]
            .compactMap { label, value in value.map { "\(label) \(String(format: "%.2f", $0))%" } }
        let cost = row.expenseRatio.map { "Expense \(String(format: "%.2f", $0))%" }
        return (returns + [cost].compactMap { $0 }).joined(separator: " · ")
    }
}

/// The ten largest funds, and the fund houses; a fund house opens the list of its funds.
private struct TopFundsScreen: View {
    let model: MutualFundsViewModel
    @State private var top: TopFundsViewModel
    @State private var fund: FundRef?
    @State private var house: FundHouse?

    init(model: MutualFundsViewModel) {
        self.model = model
        _top = State(initialValue: TopFundsViewModel(service: model.service))
    }

    var body: some View {
        List {
            if let error = top.errorText {
                Text(error).foregroundStyle(Theme.negative)
                Button("Retry") { Task { await top.load() } }
            }
            Section("Largest funds") {
                ForEach(top.funds) { row in
                    FundListRow(row: row, model: model) { fund = FundRef(code: row.schemeCode, name: row.name) }
                }
            }
            .compactRow()
            Section("Fund houses") {
                ForEach(top.houses) { item in
                    Button { house = item } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.headline)
                            Text("\(item.fundCount) \(item.fundCount == 1 ? "fund" : "funds")" +
                                 (item.aumCrore.map { " · ₹\(Int($0).formatted()) Cr" } ?? ""))
                                .font(.subheadline).foregroundStyle(Theme.muted)
                        }
                        .frame(minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            .compactRow()
        }
        .themedScroll()
        .navigationTitle("Top funds and houses")
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if top.isLoading && top.funds.isEmpty { ProgressView() } }
        .task { if top.funds.isEmpty { await top.load() } }
        .navigationDestination(item: $fund) { FundScreen(model: model, code: $0.code, name: $0.name) }
        .navigationDestination(item: $house) { HouseScreen(model: model, house: $0) }
    }
}

/// The funds of one fund house, a page at a time.
private struct HouseScreen: View {
    let model: MutualFundsViewModel
    @State private var list: FundListViewModel
    @State private var fund: FundRef?

    init(model: MutualFundsViewModel, house: FundHouse) {
        self.model = model
        _list = State(initialValue: FundListViewModel(house: house, service: model.service))
    }

    var body: some View {
        List {
            Section {
                ForEach(list.funds) { row in
                    FundListRow(row: row, model: model) { fund = FundRef(code: row.schemeCode, name: row.name) }
                }
                if list.isLoading {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let error = list.errorText {
                    Text(error).foregroundStyle(Theme.negative)
                    Button("Retry") { Task { await (list.funds.isEmpty ? list.load() : list.loadMore()) } }
                } else if list.hasMore {
                    Button("Show more (\(list.funds.count) of \(list.total))") { Task { await list.loadMore() } }
                } else if list.funds.isEmpty {
                    Text("No funds here.").foregroundStyle(Theme.muted)
                }
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .toolbar { ToolbarItem(placement: .topBarTrailing) { FundSortMenu(list: list) } }
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if list.funds.isEmpty { await list.load() } }
        .navigationDestination(item: $fund) { FundScreen(model: model, code: $0.code, name: $0.name) }
    }
}

struct FundScreen: View {
    let model: MutualFundsViewModel
    let code: String
    let name: String
    @State private var detail: FundDetail?
    @State private var error: String?
    @State private var analysis: AnalysisSubject?
    @State private var purchase: FundPurchaseFormModel?
    @State private var isSaved = false
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(detail?.name ?? name).font(.headline)
                    if let category = detail?.category?.name { Text(category).font(.caption).foregroundStyle(Theme.muted) }
                    FlowLayout(spacing: 8) {
                        if environment.switches.isOn("portfolio") { Button("Buy", systemImage: "plus") { buy() } }
                        Button("AI analysis", systemImage: "sparkles") { analysis = .fund(code: code, name: detail?.name ?? name) }
                    }
                    .buttonStyle(.compact)
                    // Without this, a list on iOS 27 stretches the buttons to the height of the row.
                    .fixedSize(horizontal: false, vertical: true)
                    if let detail {
                        ResearchIcons(symbol: detail.name, links: ResearchLinks.fundLinks(slug: detail.slug, isin: detail.isin))
                    }
                    if isSaved {
                        Label("Saved under Portfolio, India, Mutual funds.", systemImage: "checkmark.circle").font(.caption)
                            .foregroundStyle(Theme.positive).padding(.bottom, 6)
                    }
                }
                .padding(.top, 6)
            }
            .compactRow()

            if let detail {
                ForEach(detail.sections) { section in
                    Section(section.title) {
                        ForEach(section.figures) { figure in
                            LabeledContent(figure.label) { Text(figure.value).monospacedDigit() }.font(.footnote).compactRow()
                        }
                    }
                }
                if let about = detail.description {
                    Section("About") { ExpandableText(text: about).compactRow() }
                }
            } else if let error {
                Section {
                    Text(error).foregroundStyle(Theme.negative)
                    Button("Retry") { Task { await load() } }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .themedScroll()
        .environment(\.defaultMinListRowHeight, 32)
        .navigationTitle("Fund")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                StarButton(isOn: model.isFavorite(fund: code), name: name) { Task { await model.toggleFavorite(fund: code) } }
            }
        }
        .task { if detail == nil { await load() } }
        .navigationDestination(item: $analysis) { AnalysisScreen(subject: $0) }
        .popup(item: $purchase) { form in FundPurchasePopup(model: form) { isSaved = true } }
    }

    /// Records a SIP or lump sum the person bought; nothing is ordered anywhere.
    private func buy() {
        guard let service = environment.makeOwnFundsService() else { return }
        isSaved = false
        purchase = FundPurchaseFormModel(service: service, plan: FundPlanRef(schemeCode: code, plan: .direct, name: detail?.name ?? name))
    }

    private func load() async {
        error = nil
        do {
            detail = try await model.service.fund(code: code)
        } catch is CancellationError {
            return
        } catch {
            self.error = (error as? APIError)?.userMessage ?? error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack { MutualFundsScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

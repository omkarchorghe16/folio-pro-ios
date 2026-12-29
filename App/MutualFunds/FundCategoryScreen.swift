import FolioKit
import SwiftUI

/// The order of a list of funds, as a button of the navigation bar.
struct FundSortMenu: View {
    let list: FundListViewModel
    /// Set where the person can have an order of their own.
    var usesOwnOrder: Binding<Bool>?

    private var choice: Binding<FundSort?> {
        Binding(get: { usesOwnOrder?.wrappedValue == true ? nil : list.sort }, set: { sort in
            usesOwnOrder?.wrappedValue = sort == nil
            if let sort { Task { await list.select(sort: sort) } }
        })
    }

    var body: some View {
        Menu("Sort", systemImage: "line.3.horizontal.decrease") {
            Picker("Sort", selection: choice) {
                if usesOwnOrder != nil { Text("My order").tag(FundSort?.none) }
                ForEach(FundSort.allCases) { Text($0.title).tag(FundSort?.some($0)) }
            }
        }
        .accessibilityValue(choice.wrappedValue?.title ?? "My order")
    }
}

/// The funds of one category: sorted by a figure a page at a time, or all of them in the person's own order (drag to change it).
struct FundCategoryScreen: View {
    let model: MutualFundsViewModel
    @State private var list: FundListViewModel
    @State private var fund: FundRef?
    @State private var analysis: AnalysisSubject?
    @State private var own: OwnFundOrderModel
    @State private var usesOwnOrder: Bool
    private let category: FundCategory

    init(model: MutualFundsViewModel, category: FundCategory) {
        self.model = model
        self.category = category
        _own = State(initialValue: OwnFundOrderModel(category: category, service: model.service))
        // An order that was made here or on the web is what the person wants to see.
        _usesOwnOrder = State(initialValue: !model.fundOrder(of: category).isEmpty)
        _list = State(initialValue: FundListViewModel(category: category, service: model.service))
    }

    var body: some View {
        List {
            Section {
                if usesOwnOrder { ownRows } else { sortedRows }
            } footer: {
                if let message = own.message ?? model.message { Text(message) }
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .toolbar {
            if let category = list.category {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("AI analysis of this category", systemImage: "sparkles") {
                        analysis = .fundCategory(key: category.key, name: category.name)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) { FundSortMenu(list: list, usesOwnOrder: $usesOwnOrder) }
        }
        .reorderMode(isAvailable: usesOwnOrder && own.funds.count > 1)
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: usesOwnOrder) {
            if usesOwnOrder {
                await own.load(order: model.fundOrder(of: category))
            } else if list.funds.isEmpty {
                await list.load()
            }
        }
        .navigationDestination(item: $fund) { FundScreen(model: model, code: $0.code, name: $0.name) }
        .navigationDestination(item: $analysis) { AnalysisScreen(subject: $0) }
    }

    @ViewBuilder private var ownRows: some View {
        ForEach(own.funds) { row in
            FundListRow(row: row, model: model) { fund = FundRef(code: row.schemeCode, name: row.name) }
        }
        .onMove { source, destination in
            Task { if let codes = await own.move(from: source, to: destination) { model.rememberFundOrder(codes, of: category) } }
        }
        if own.isLoading { ProgressView().frame(maxWidth: .infinity) }
    }

    @ViewBuilder private var sortedRows: some View {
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

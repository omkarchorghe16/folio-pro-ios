import FolioKit
import SwiftUI

/// The Search tab: find a US or India stock and open its page.
struct SearchScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        NavigationStack {
            if let symbols = environment.makeSymbolSearchService() {
                SearchContent(symbols: symbols).id(environment.revision)
            } else {
                ContentUnavailableView {
                    Label("No backend address", systemImage: "network.slash")
                } description: {
                    Text("Set the address of the backend under More, Environment, or switch on demo data.")
                }
                .navigationTitle("Search")
            }
        }
    }
}

private struct SearchContent: View {
    @State private var model: StockSearchViewModel
    @State private var opened: StockRef?
    @State private var saving: SaveRequest?

    init(symbols: any SymbolSearchServicing) {
        _model = State(initialValue: StockSearchViewModel(symbols: symbols))
    }

    var body: some View {
        List {
            ForEach(model.matches) { match in
                HStack {
                    Button { opened = match } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(match.symbol).font(.subheadline.weight(.semibold))
                                Text(match.market.title).font(.caption2).foregroundStyle(Theme.accent)
                            }
                            Text(match.name).font(.caption).foregroundStyle(Theme.muted).oneLine()
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the stock")
                    StockStar(stock: match) { saving = $0 }
                }
                .compactRow()
            }
            if let note = model.note {
                Text(note).foregroundStyle(Theme.muted).compactRow()
            }
        }
        .listStyle(.plain)
        .themedScroll()
        .overlay {
            if model.query.isEmpty {
                ContentUnavailableView("Find a stock", systemImage: "magnifyingglass",
                                       description: Text("Type a US or India ticker or company name."))
            } else if model.isSearching && model.matches.isEmpty {
                ProgressView("Searching…")
            }
        }
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ticker or company")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .task(id: model.query) {
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { await model.search() }
        }
        .saveToWatchlistPopup($saving)
        .loadsStockStars(WatchlistMarket.allCases)
        .navigationDestination(item: $opened) { StockScreen(stock: $0) }
    }
}

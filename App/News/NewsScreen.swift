import FolioKit
import SwiftUI

/// The news of the stocks in your favorite watchlists, newest day first, taken from their saved AI analyses.
struct NewsScreen: View {
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let watchlists = environment.makeWatchlistsService(), let analyses = environment.makeAnalysisService() {
            NewsContent(model: NewsViewModel(watchlists: watchlists, analyses: analyses,
                                             market: environment.switches.watchlistMarkets().first ?? .us))
                .id(environment.revision)
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct NewsContent: View {
    @State private var model: NewsViewModel
    @State private var opened: StockRef?
    @Environment(AppEnvironmentModel.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: @autoclosure @escaping () -> NewsViewModel) {
        _model = State(wrappedValue: model())
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .navigationTitle("News")
            .navigationBarTitleDisplayMode(.inline)
            .marketSwitch(environment.switches.watchlistMarkets(),
                          selection: Binding(get: { model.market }, set: { market in Task { await model.select(market: market) } }), title: \.title)
            .navigationDestination(item: $opened) { StockScreen(stock: $0) }
            .task { await model.load() }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ProgressView("Collecting the news…")
        case let .failed(message):
            ContentUnavailableView {
                Label("News unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.prominentButton()
            }
        case .loaded where !model.hasFavoriteList:
            ContentUnavailableView("No favorite watchlist", systemImage: "star",
                                   description: Text("Star a \(model.market.title) watchlist to see the news of its stocks here."))
        case .loaded where model.days.isEmpty:
            ContentUnavailableView("No news saved", systemImage: "newspaper", description: Text(notes))
        case .loaded:
            list
        }
    }

    private var list: some View {
        List {
            ForEach(model.days) { day in
                Section {
                    ForEach(day.items) { item in row(item).compactRow() }
                } header: {
                    CompactHeader(title: day.title)
                }
            }
            Section { Text(notes).font(.caption).foregroundStyle(Theme.muted).compactRow() }
        }
        .listStyle(.insetGrouped)
        .themedScroll()
        .refreshable { await model.load() }
    }

    /// Opens the stock; with several stocks a menu asks which one.
    @ViewBuilder private func row(_ item: NewsItem) -> some View {
        if item.stocks.count > 1 {
            Menu {
                ForEach(item.stocks) { stock in Button("Open \(stock.symbol)") { opened = stock } }
            } label: {
                label(item)
            }
            .buttonStyle(.plain)
        } else {
            Button { opened = item.stocks.first } label: { label(item) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens \(item.stocks.first?.symbol ?? "the stock")")
        }
    }

    private func label(_ item: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.headline).font(.subheadline).lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
            Text(item.detail).font(.caption).foregroundStyle(Theme.muted).oneLine()
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// Where the news comes from, and what is missing.
    private var notes: String {
        var parts = ["The news comes from the saved AI analysis of each stock and is as new as that analysis. Fetch AI on a stock renews it."]
        let missing = model.withoutAnalysis.map(\.symbol)
        if !missing.isEmpty {
            let more = missing.count > 6 ? " and \(missing.count - 6) more" : ""
            parts.append("No analysis yet: \(missing.prefix(6).joined(separator: ", "))\(more).")
        }
        if model.failedCount > 0 {
            parts.append(model.failedCount == 1 ? "One analysis could not be loaded." : "\(model.failedCount) analyses could not be loaded.")
        }
        return parts.joined(separator: " ")
    }
}

#Preview {
    NavigationStack { NewsScreen() }
        .environment(AppEnvironmentModel(store: DemoSettingsStore()))
        .preferredColorScheme(.dark)
}

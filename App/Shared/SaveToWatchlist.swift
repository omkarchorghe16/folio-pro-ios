import FolioKit
import SwiftUI

/// What a "+" beside a ticker asks for: this stock or ETF saved to one of the watchlists of its market.
struct SaveRequest: Identifiable {
    let stock: StockRef
    var id: String { stock.id }
}

/// The small "+" beside a stock or ETF ticker.
struct AddToWatchlistButton: View {
    let stock: StockRef
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus.circle")
                .foregroundStyle(Theme.primary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(stock.symbol) to a watchlist")
    }
}

extension View {
    /// Opens the watchlist picker as a popup while `request` is set.
    func saveToWatchlistPopup(_ request: Binding<SaveRequest?>) -> some View {
        modifier(SaveToWatchlistPopupModifier(request: request))
    }
}

private struct SaveToWatchlistPopupModifier: ViewModifier {
    @Binding var request: SaveRequest?
    @Environment(AppEnvironmentModel.self) private var environment

    func body(content: Content) -> some View {
        content.popup(item: $request) { request in
            SaveToWatchlistPopup(stock: request.stock, watchlists: environment.makeWatchlistsService(),
                                 symbols: environment.makeSymbolSearchService())
        }
    }
}

/// Asks which watchlist of the stock's market to save it to; lists that hold it already are marked.
private struct SaveToWatchlistPopup: View {
    @State private var model: SaveToWatchlistModel?
    let stock: StockRef
    @Environment(\.dismiss) private var systemDismiss

    init(stock: StockRef, watchlists: (any WatchlistsServicing)?, symbols: (any SymbolSearchServicing)?) {
        self.stock = stock
        _model = State(initialValue: watchlists.map { SaveToWatchlistModel(stock: stock, watchlists: $0, symbols: symbols) })
    }

    var body: some View {
        NavigationStack {
            Group {
                if let model { content(model) } else {
                    ContentUnavailableView("No backend address", systemImage: "network.slash")
                }
            }
            .background(Theme.background)
            .navigationTitle("Add \(stock.symbol)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismissPopup(systemDismiss) } } }
        }
        .task { await model?.load() }
    }

    @ViewBuilder private func content(_ model: SaveToWatchlistModel) -> some View {
        switch model.state {
        case .loading:
            ProgressView("Loading your watchlists…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .failed(message):
            ContentUnavailableView {
                Label("Watchlists unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.buttonStyle(.borderedProminent)
            }
        case .loaded:
            List {
                Section {
                    Text(stock.name.isEmpty || stock.name == stock.symbol ? stock.symbol : "\(stock.symbol) · \(stock.name)")
                        .font(.headline)
                    if let warning = model.warning {
                        Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.accent)
                    }
                }
                .listRowBackground(Theme.panel)
                Section {
                    ForEach(model.lists) { list in row(list, model) }
                    if model.lists.isEmpty {
                        Text("You have no \(stock.market.title) watchlists yet.").foregroundStyle(Theme.muted)
                    }
                } header: {
                    Text("Save to which \(stock.market.title) watchlist?")
                } footer: {
                    if let note = model.note { Text(note) }
                }
                .listRowBackground(Theme.panel)
            }
            .themedScroll()
        }
    }

    private func row(_ list: Watchlist, _ model: SaveToWatchlistModel) -> some View {
        let holds = model.holds(list)
        return Button {
            Task { await model.add(to: list) }
        } label: {
            HStack {
                Text(list.name)
                if list.isFavorite { Image(systemName: "star.fill").foregroundStyle(Theme.accent) }
                Spacer()
                if holds {
                    Label("Already in it", systemImage: "checkmark").labelStyle(.titleAndIcon).font(.caption).foregroundStyle(Theme.muted)
                } else {
                    Image(systemName: "plus.circle").foregroundStyle(Theme.primary)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(holds || model.isSaving)
        .accessibilityLabel(holds ? "\(list.name), already holds \(stock.symbol)" : "Add \(stock.symbol) to \(list.name)")
    }
}

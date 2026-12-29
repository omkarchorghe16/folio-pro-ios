import FolioKit
import SwiftUI

/// What a "+" beside a ticker asks for: this stock or ETF saved to one of the watchlists of its market.
struct SaveRequest: Identifiable {
    let stock: StockRef
    /// The star was tapped: it is also marked as a favorite.
    var stars = false
    /// Why a star was not saved; shown instead of the watchlists.
    var problem: String?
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
        content
            .popup(item: Binding(get: { request?.problem == nil ? request : nil }, set: { request = $0 }), onDismiss: reloadStars) { request in
                SaveToWatchlistPopup(request: request, watchlists: environment.makeWatchlistsService(),
                                     symbols: environment.makeSymbolSearchService())
            }
            .noticePopup("Could not save", message: request?.problem ?? "",
                         isPresented: Binding(get: { request?.problem != nil }, set: { if !$0 { request = nil } }))
    }

    private func reloadStars() {
        guard let service = environment.makeWatchlistsService() else { return }
        Task { for market in WatchlistMarket.allCases { await environment.favorites.load(market, from: service) } }
    }
}

/// Asks which watchlists of the stock's market to save it to: a find box (with many lists), a tick box per list, lists that hold it
/// already shown ticked and locked, and Save for all the ticked ones at once.
private struct SaveToWatchlistPopup: View {
    @State private var model: SaveToWatchlistModel?
    let request: SaveRequest
    private var stock: StockRef { request.stock }
    @Environment(\.dismiss) private var systemDismiss

    init(request: SaveRequest, watchlists: (any WatchlistsServicing)?, symbols: (any SymbolSearchServicing)?) {
        self.request = request
        _model = State(initialValue: watchlists.map {
            SaveToWatchlistModel(stock: request.stock, watchlists: $0, symbols: symbols, starsStock: request.stars)
        })
    }

    var body: some View {
        PopupFrame("Add \(stock.symbol)", message: request.stars ? "A favorite belongs to a watchlist. Pick one, and the star is set too." : nil) {
            Group {
                if let model { content(model) } else {
                    ContentUnavailableView("No backend address", systemImage: "network.slash")
                }
            }
        } footer: {
            Button("Close") { dismissPopup(systemDismiss) }.buttonStyle(.popupSecondary)
            Button(model?.isSaving == true ? "Saving…" : "Save") { Task { await model?.saveSelected() } }
                .buttonStyle(.popupPrimary)
                .disabled(model?.selected.isEmpty != false || model?.isSaving == true)
        }
        .onTapOutsidePopup { if model?.isSaving != true { dismissPopup(systemDismiss) } }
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
                Button("Retry") { Task { await model.load() } }.prominentButton()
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
                .listRowBackground(Theme.panelRaised)
                Section {
                    if model.lists.count > 4 {
                        TextField("Find a watchlist", text: Bindable(model).query)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().frame(minHeight: 44)
                    }
                    ForEach(model.shown) { list in row(list, model) }
                    if model.lists.isEmpty {
                        Text("You have no \(stock.market.title) watchlists yet.").foregroundStyle(Theme.muted)
                    } else if model.shown.isEmpty {
                        Text("No watchlist matches.").foregroundStyle(Theme.muted)
                    }
                } header: {
                    Text("Tick the \(stock.market.title) watchlists to save it to")
                } footer: {
                    if let note = model.note { Text(note) }
                }
                .listRowBackground(Theme.panelRaised)
            }
            .popupScroll()
        }
    }

    private func row(_ list: Watchlist, _ model: SaveToWatchlistModel) -> some View {
        let holds = model.holds(list)
        let ticked = holds || model.isSelected(list)
        let tickedWord = ticked ? "ticked" : "not ticked"
        return Button {
            model.toggle(list)
        } label: {
            HStack {
                Image(systemName: ticked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(holds ? Theme.muted : Theme.primary)
                Text(list.name)
                if list.isFavorite { Image(systemName: "star.fill").foregroundStyle(Theme.accent) }
                Spacer()
                if holds { Text("Already in it").font(.caption).foregroundStyle(Theme.muted) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(holds || model.isSaving)
        .accessibilityLabel(holds ? "\(list.name), already holds \(stock.symbol)" : "\(list.name), \(tickedWord)")
        .accessibilityAddTraits(ticked ? .isSelected : [])
    }
}

import FolioKit
import SwiftUI

/// The figures of two stocks side by side.
struct CompareScreen: View {
    let pair: StockPair
    @Environment(AppEnvironmentModel.self) private var environment

    var body: some View {
        if let service = environment.makeStockDataService() {
            CompareContent(model: CompareViewModel(pair: pair, service: service))
        } else {
            ContentUnavailableView("No backend address", systemImage: "network.slash")
        }
    }
}

private struct CompareContent: View {
    @State private var model: CompareViewModel
    @State private var opened: StockRef?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: @autoclosure @escaping () -> CompareViewModel) {
        _model = State(wrappedValue: model())
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .navigationTitle("\(model.pair.first.symbol) and \(model.pair.second.symbol)")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $opened) { StockScreen(stock: $0) }
            .task { await model.load() }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ProgressView("Loading both stocks…")
        case let .failed(message):
            ContentUnavailableView {
                Label("Comparison unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { Task { await model.load() } }.prominentButton()
            }
        case .loaded where model.groups.isEmpty:
            ContentUnavailableView("No figures", systemImage: "tray", description: Text("Nothing is known about these two stocks yet."))
        case .loaded:
            list
        }
    }

    private var list: some View {
        List {
            Section {
                columns(label: Text(model.isRefreshing ? "Updating…" : "").font(.caption).foregroundStyle(Theme.muted),
                        first: name(model.pair.first), second: name(model.pair.second))
                    .compactRow()
                if let message = model.message {
                    Label(message, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.negative).compactRow()
                }
            }
            ForEach(model.groups) { group in
                Section {
                    ForEach(group.rows) { row in
                        columns(label: Text(row.label).foregroundStyle(Theme.muted),
                                first: Text(row.first).fontWeight(.medium), second: Text(row.second).fontWeight(.medium))
                            .font(.footnote).monospacedDigit()
                            .frame(minHeight: 28)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(row.label)
                            .accessibilityValue("\(model.pair.first.symbol) \(spoken(row.first)), \(model.pair.second.symbol) \(spoken(row.second))")
                            .compactRow()
                    }
                } header: {
                    CompactHeader(title: group.title)
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 34)
        .themedScroll()
        .refreshable { await model.load() }
    }

    /// The label and the two values in three columns; with very large text the label goes above the values.
    private func columns(label: some View, first: some View, second: some View) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let outer = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return outer {
            label.frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                first.frame(maxWidth: .infinity, alignment: isLarge ? .leading : .trailing)
                second.frame(maxWidth: .infinity, alignment: isLarge ? .leading : .trailing)
            }
            .multilineTextAlignment(isLarge ? .leading : .trailing)
            .containerRelativeFrame(.horizontal) { width, _ in isLarge ? width - 72 : width * 0.56 }
        }
    }

    private func name(_ stock: StockRef) -> some View {
        Button { opened = stock } label: {
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 1) {
                Text(stock.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.link)
                Text(stock.name).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(stock.symbol), \(stock.name)")
        .accessibilityHint("Opens the stock")
    }

    private func spoken(_ value: String) -> String { value == PriceFormat.missing ? "not known" : value }
}

/// The stocks to choose two from.
struct CompareChoice: Identifiable {
    let stocks: [StockRef]
    var id: String { stocks.map(\.id).joined(separator: ",") }
}

/// Asks which two stocks to compare; a third tick takes the place of the first.
struct ComparePopup: View {
    let choice: CompareChoice
    let compare: (StockPair) -> Void
    @State private var ticked: [StockRef] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame("Compare two stocks") {
            List(choice.stocks) { stock in
                let isTicked = ticked.contains(stock)
                Button { toggle(stock) } label: {
                    HStack {
                        Image(systemName: isTicked ? "checkmark.square.fill" : "square").foregroundStyle(Theme.primary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(stock.symbol).font(.subheadline.weight(.semibold))
                            Text(stock.name).font(.caption).foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(stock.symbol), \(stock.name), \(isTicked ? "ticked" : "not ticked")")
                .accessibilityAddTraits(isTicked ? .isSelected : [])
                .compactRow(background: Theme.panelRaised)
            }
            .popupScroll()
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button("Compare") {
                if ticked.count == 2 { compare(StockPair(first: ticked[0], second: ticked[1])) }
                dismissPopup(dismiss)
            }
            .buttonStyle(.popupPrimary).disabled(ticked.count != 2)
        }
    }

    private func toggle(_ stock: StockRef) {
        if let index = ticked.firstIndex(of: stock) {
            ticked.remove(at: index)
        } else {
            ticked = (ticked + [stock]).suffix(2)
        }
    }
}

#Preview {
    NavigationStack {
        CompareScreen(pair: StockPair(first: StockRef(market: .us, symbol: "AAA", name: "Alpha Corp"),
                                      second: StockRef(market: .us, symbol: "BBB", name: "Beta Ltd")))
    }
    .environment(AppEnvironmentModel(store: DemoSettingsStore()))
    .preferredColorScheme(.dark)
}

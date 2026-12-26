import FolioKit
import SwiftUI

/// The stocks of a list as a table of the person's chosen columns (the same as the web table). Swipe sideways for more columns;
/// tap a header to sort by it (again to turn it round, a third time for the usual order); tap a symbol to open the stock.
struct WatchlistTableView: View {
    let model: WatchlistsViewModel
    let list: Watchlist

    private let symbolWidth: CGFloat = 92
    private let columnWidth: CGFloat = 116
    /// The 52-week range bar and the space before it; grows with the text size like the bar.
    @ScaledMetric(relativeTo: .caption2) private var rangeWidth: CGFloat = 152

    private func width(of column: WatchlistColumn) -> CGFloat {
        column.key == WeekRange.columnKey ? min(rangeWidth, WeekRangeBar.maximumWidth + 20) : columnWidth
    }

    var body: some View {
        let columns = model.tableColumns.filter { $0.key != "symbol" }
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(model.tableItems(of: list)) { item in
                        HStack(spacing: 0) {
                            NavigationLink(value: StockRef(market: list.market,
                                                           symbol: WatchlistSymbol.normalized(item.symbol, market: list.market),
                                                           name: item.name)) {
                                Text(item.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.primary)
                                    .frame(width: symbolWidth, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            ForEach(columns) { column in
                                cell(item, column).frame(width: width(of: column), alignment: .trailing)
                            }
                        }
                        .padding(.vertical, 10)
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                        Divider().overlay(Theme.panelRaised)
                    }
                } header: {
                    HStack(spacing: 0) {
                        heading("Symbol", key: "symbol", width: symbolWidth, alignment: .leading)
                        ForEach(columns) { heading($0.label, key: $0.key, width: width(of: $0), alignment: .trailing) }
                    }
                    .background(Theme.background)
                }
            }
            .padding(.horizontal)
        }
        .background(Theme.background)
    }

    @ViewBuilder private func cell(_ item: WatchlistItem, _ column: WatchlistColumn) -> some View {
        if column.key == WeekRange.columnKey, let range = model.weekRange(for: item) {
            WeekRangeBar(range: range, market: list.market)
        } else {
            Text(model.cell(item, column, currency: list.currency)).font(.subheadline).monospacedDigit().lineLimit(2)
        }
    }

    private func heading(_ title: String, key: String, width: CGFloat, alignment: Alignment) -> some View {
        let column = WatchlistColumn.all.first { $0.key == key }
        let isSorted = model.sortKey == key
        return Button {
            if let column { model.toggleSort(column) }
        } label: {
            HStack(spacing: 2) {
                Text(title).font(.caption.weight(.semibold)).lineLimit(2)
                if isSorted { Image(systemName: model.sortAscending ? "chevron.up" : "chevron.down").font(.caption2) }
            }
            .frame(width: width, alignment: alignment)
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSorted ? Theme.primary : Theme.muted)
        .accessibilityLabel(isSorted ? "\(title), sorted \(model.sortAscending ? "ascending" : "descending")" : "Sort by \(title)")
    }
}

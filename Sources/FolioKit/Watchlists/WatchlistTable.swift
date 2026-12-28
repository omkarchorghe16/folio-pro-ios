import Foundation

/// The watchlist as a table: one column for each of the person's chosen columns (the same choice as the web table), a cell
/// for each stock, and sorting by a tapped column. A pure helper, so it is tested without a screen.
public enum WatchlistTable {
    /// Columns a table cell cannot show as text.
    private static let skipped: Set<String> = ["image", "trend", "description", "pros", "cons"]

    /// The chosen keys that have a cell, in the person's order.
    public static func columns(for keys: [String]) -> [WatchlistColumn] {
        keys.compactMap { key in skipped.contains(key) ? nil : WatchlistColumn.all.first { $0.key == key } }
    }

    /// The text of one cell; a dash when the feed has nothing. The 52-week range is a sentence here; the screen draws it as a bar.
    public static func cell(_ item: WatchlistItem, _ column: WatchlistColumn, quote: Quote?, currency: String, market: WatchlistMarket) -> String {
        switch column.key {
        case "symbol": return item.symbol
        case "name": return quote?.companyName ?? (item.name.isEmpty ? PriceFormat.missing : item.name)
        case "price": return PriceFormat.price(quote?.price, currency: currency)
        case "change": return PriceFormat.percent(quote?.changePercent)
        case WeekRange.columnKey: return WeekRange(quote: quote)?.summary(market: market) ?? PriceFormat.missing
        default: return column.text(quote?.extras[column.key], market: market)
        }
    }

    /// What the column sorts by: a number when the value is one, else its text; nil when there is nothing to sort by.
    private static func sortValue(_ item: WatchlistItem, _ column: WatchlistColumn, quote: Quote?) -> (number: Double?, text: String?) {
        switch column.key {
        case "symbol": return (nil, item.symbol)
        case "name": return (nil, quote?.companyName ?? item.name)
        case "price": return (quote?.price, nil)
        case "change": return (quote?.changePercent, nil)
        case WeekRange.columnKey: return (WeekRange(quote: quote)?.fraction, nil)
        default:
            switch quote?.extras[column.key] {
            case let .number(value)?: return (value, nil)
            case let .text(value)?: return (nil, value)
            case nil: return (nil, nil)
            }
        }
    }

    /// The items sorted by a column, those without a value last. Favorites stay on top whatever the column (as on the web), in the
    /// same order among themselves. Without a column: favorites first, then by symbol.
    public static func sorted(_ items: [WatchlistItem], by column: WatchlistColumn?, ascending: Bool,
                              quote: (WatchlistItem) -> Quote?) -> [WatchlistItem] {
        guard let column else {
            return items.sorted { $0.isFavorite != $1.isFavorite ? $0.isFavorite : $0.symbol < $1.symbol }
        }
        let withValue = items.filter { let v = sortValue($0, column, quote: quote($0)); return v.number != nil || v.text != nil }
        let without = items.filter { !withValue.contains($0) }.sorted { $0.symbol < $1.symbol }
        let ordered = withValue.sorted { left, right in
            let a = sortValue(left, column, quote: quote(left)), b = sortValue(right, column, quote: quote(right))
            if let x = a.number, let y = b.number, x != y { return ascending ? x < y : x > y }
            if let x = a.text, let y = b.text, x != y {
                let order = x.localizedCaseInsensitiveCompare(y)
                return ascending ? order == .orderedAscending : order == .orderedDescending
            }
            return left.symbol < right.symbol
        }
        let all = ordered + without
        return all.filter(\.isFavorite) + all.filter { !$0.isFavorite }
    }
}

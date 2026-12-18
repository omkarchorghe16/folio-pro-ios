import Foundation

/// Moving rows by dragging, as SwiftUI's `onMove` reports it: the rows at `source` go before the row that was at
/// `destination` (an index in the list as it was before the move).
public enum ListOrder {
    public static func moved<Element>(_ items: [Element], from source: IndexSet, to destination: Int) -> [Element] {
        let valid = source.filter { items.indices.contains($0) }
        guard !valid.isEmpty else { return items }
        let moving = valid.map { items[$0] }
        var rest = items.enumerated().filter { !valid.contains($0.offset) }.map(\.element)
        let target = destination - valid.filter { $0 < destination }.count
        rest.insert(contentsOf: moving, at: min(max(target, 0), rest.count))
        return rest
    }
}

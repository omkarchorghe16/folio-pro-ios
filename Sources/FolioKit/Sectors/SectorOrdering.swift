import Foundation

/// How the sector list is arranged: favorites first, then the rest, each part in the user's saved order. Sectors the
/// saved order does not name (new ones) follow in the order given, as in the web app.
public enum SectorOrdering {
    public static func arrange(_ sectors: [ResearchSector], favorites: Set<Int>, order: [Int]) -> [ResearchSector] {
        let place = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let unnamed = order.count
        let ordered = sectors.enumerated().sorted { left, right in
            let leftPlace = place[left.element.id] ?? unnamed
            let rightPlace = place[right.element.id] ?? unnamed
            return leftPlace == rightPlace ? left.offset < right.offset : leftPlace < rightPlace
        }.map(\.element)
        return ordered.filter { favorites.contains($0.id) } + ordered.filter { !favorites.contains($0.id) }
    }
}

import Foundation

/// One box of the portfolio map; its area is the holding's share. Positions and sizes are fractions of the map's width and height.
public struct MapTile: Equatable, Identifiable, Sendable {
    public let holding: ValuedHolding
    public let left: Double
    public let top: Double
    public let width: Double
    public let height: Double

    public var id: String { holding.id }

    /// Boxes kept close to square (a squarified tree map, as on the web). `holdings` are largest first, `aspect` is the map's width
    /// by its height.
    public static func layOut(_ holdings: [ValuedHolding], aspect: Double) -> [MapTile] {
        let total = holdings.reduce(0) { $0 + $1.value }
        guard total > 0, aspect > 0 else { return [] }
        var rest = holdings.map { (holding: $0, size: $0.value / total * aspect) }[...]
        var area = (left: 0.0, top: 0.0, width: aspect, height: 1.0)
        var tiles: [MapTile] = []

        func worst(_ sizes: [Double], _ side: Double) -> Double {
            let sum = sizes.reduce(0, +)
            return sizes.map { max(side * side * $0 / (sum * sum), sum * sum / (side * side * $0)) }.max() ?? .infinity
        }

        while !rest.isEmpty {
            let side = min(area.width, area.height)
            let sizes = rest.map(\.size)
            var count = 1
            while count < sizes.count, worst(Array(sizes[0...count]), side) <= worst(Array(sizes[0..<count]), side) { count += 1 }
            let depth = sizes[0..<count].reduce(0, +) / side
            let isColumn = area.width >= area.height
            var offset = 0.0
            for (holding, size) in rest.prefix(count) {
                let length = size / depth
                let box = isColumn ? (area.left, area.top + offset, depth, length) : (area.left + offset, area.top, length, depth)
                tiles.append(MapTile(holding: holding, left: box.0 / aspect, top: box.1, width: box.2 / aspect, height: box.3))
                offset += length
            }
            if isColumn {
                area.left += depth
                area.width -= depth
            } else {
                area.top += depth
                area.height -= depth
            }
            rest = rest.dropFirst(count)
        }
        return tiles
    }
}

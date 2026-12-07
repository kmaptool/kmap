import Foundation

/// A node count says little of a drawing's size, so a cut gets finer only after a tile overflows.
struct TileCut {
    private static let leastNodes = 200_000

    let nodes: Int
    var areas: [TileArea]?

    func halving(_ indexes: Set<Int>, of tiles: [MapTile]) -> TileCut? {
        let current = tiles.map(\.area)
        let next = AreaHalving.halve(current, at: indexes)
        return next.count > current.count ? TileCut(nodes: nodes, areas: next) : nil
    }

    func halvingAll() -> TileCut? {
        nodes / 2 >= Self.leastNodes ? TileCut(nodes: nodes / 2) : nil
    }
}

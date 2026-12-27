import Foundation

/// The edges of a tile that are samples of its neighbours. A node between 4 cells is a sample of
/// the cell to the south-east. Without that tile it is taken from the one to the north-east, and
/// then from the one to the south-west.
struct HGTSeam {
    /// From north to south.
    let east: [HGTSeamNode]
    /// From west to east. The corner is in both.
    let south: [HGTSeamNode]

    /// - Parameter lines: from the last sample of a row to the east edge.
    init(of cell: DegreeCell, in directory: URL, _ grid: HGTGrid, lines: Int) {
        let side = grid.side, last = side - 1
        func read(north: Int, east: Int, _ nodes: [Int]) -> [UInt16]? {
            let neighbour = cell.offset(north: north, east: east)
            return HGTNodes.read(nodes, of: directory.appendingPathComponent(neighbour.tileName), grid)
        }
        let eastward = read(north: 0, east: 1, (0..<side).map { HGTEdge.west.node($0, grid, inwards: 0) })
        let southward = read(north: -1, east: 0, (0..<side).map { HGTEdge.north.node($0, grid, inwards: 0) })
        let northEast = eastward?[0] ?? read(north: 1, east: 1, [last * side])?[0]
        let southEast = read(north: -1, east: 1, [0])?[0] ?? eastward?[last] ?? southward?[last]
        self.east = (0..<side).map { row in
            HGTSeamNode(
                node: HGTEdge.east.node(row, grid, inwards: 0),
                inner: HGTEdge.east.node(row, grid, inwards: lines),
                sample: row == 0 ? northEast : row == last ? southEast : eastward?[row]
            )
        }
        self.south = (0..<side).map { column in
            HGTSeamNode(
                node: HGTEdge.south.node(column, grid, inwards: 0),
                inner: HGTEdge.south.node(column, grid, inwards: 1),
                sample: column == last ? southEast : southward?[column]
            )
        }
    }

    /// The south edge without a neighbour, then the east one, and the lines from the last sample to
    /// the east edge. Older versions left 0 in them.
    func gaps(lines: Int, _ grid: HGTGrid) -> [HGTGap] {
        let last = east.count - 1, corner = east[last...]
        func edge(_ nodes: some Sequence<HGTSeamNode>) -> [HGTGapNode] {
            nodes.filter { $0.sample == nil }.map {
                HGTGapNode(node: $0.node, far: $0.inner, near: $0.inner, line: 0, lines: 1)
            }
        }
        func between(_ rows: Range<Int>, _ line: Int) -> [HGTGapNode] {
            rows.map { row in
                HGTGapNode(
                    node: HGTEdge.east.node(row, grid, inwards: line),
                    far: east[row].node,
                    near: east[row].inner,
                    line: line,
                    lines: lines
                )
            }
        }
        // The nodes of the last row are of the tile to the south.
        let hasSouth = south[0].sample != nil, end = hasSouth ? last..<last : last..<(last + 1)
        let past = 1..<lines
        let southEdge = HGTGap(
            own: edge(south.dropLast(lines)),
            shared: hasSouth ? [] : edge(corner) + past.flatMap { between(end, $0) }
        )
        let eastEdge = HGTGap(own: edge(east[..<last]), shared: hasSouth ? [] : edge(corner))
        let columns = past.map { HGTGap(own: between(0..<last, $0), shared: between(end, $0)) }
        return ([southEdge, eastEdge] + columns).filter { !$0.own.isEmpty }
    }
}

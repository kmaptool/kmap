/// A cell converted and not yet written.
struct HGTDraft {
    let margin: HGTMargin
    var tile: HGTTile
    /// Nodes with a height.
    private(set) var known = 0
    /// Whether the raster of the cell itself has one. The nodes it does not reach have those of its
    /// neighbours.
    private(set) var hasOwn = false
    /// The nodes without a height in any raster: of the edges, the margin and the line beside it.
    private(set) var holes: Set<Int> = []

    init(_ grid: HGTGrid, margin: HGTMargin) {
        self.margin = margin
        tile = HGTTile(grid)
    }

    var grid: HGTGrid { tile.grid }

    /// Repeats the last samples in the margin. A hole elsewhere is a hole of the source. Returns
    /// the edges with new heights.
    mutating func fillMargin() -> [HGTEdge] {
        let edges = HGTEdge.allCases.filter { margin.lines(at: $0) > 0 }
        var left = holes
        for edge in edges { fill(edge, &left) }
        return edges.filter { edge in
            // The corners are of 2 edges.
            (1..<grid.side - 1).contains { i in
                let node = edge.node(i, grid, inwards: 0)
                return holes.contains(node) && tile.sample(node) != 0
            }
        }
    }

    /// - Parameter heights: a row of them, not finite where there is none.
    mutating func set(row: Int, _ heights: UnsafePointer<Double>) {
        known += tile.set(row: row, heights)
        let start = row * grid.side, last = grid.side - 1
        if !hasOwn, margin.reaches(row: row, of: grid) {
            hasOwn = margin.columns(of: grid).contains { heights[$0].isFinite }
        }
        func note(_ columns: ClosedRange<Int>) {
            for column in columns where !heights[column].isFinite { holes.insert(start + column) }
        }
        if row <= margin.north || row >= last - margin.south {
            note(0...last)
        } else {
            note(0...margin.west)
            note(last - margin.east...last)
        }
    }

    /// The nodes between 2 with a height are in line with both.
    private mutating func fill(_ edge: HGTEdge, _ left: inout Set<Int>) {
        let lines = margin.lines(at: edge)
        for i in 0..<grid.side {
            let last = edge.node(i, grid, inwards: lines), outer = edge.node(i, grid, inwards: 0)
            if left.contains(last) { continue }
            if left.remove(outer) != nil { tile.set(outer, tile.sample(last)) }
            for line in 1..<lines {
                let node = edge.node(i, grid, inwards: line)
                guard left.remove(node) != nil else { continue }
                tile.set(node, tile.slope(edge, i, line: line, of: lines))
            }
        }
    }
}

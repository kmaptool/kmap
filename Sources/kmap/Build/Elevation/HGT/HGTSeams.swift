import Foundation

/// Makes the tiles of a folder agree at their common nodes.
struct HGTSeams {
    /// The tiles that take samples of a new one, in cells from it. Each goes by those before it.
    private static let takers: [(north: Int, east: Int)] = [(-1, -1), (0, -1), (1, 0), (1, -1)]

    let directory: URL
    let grid: HGTGrid
    /// Of the source of the tiles.
    let steps: LongitudeSteps

    /// Gives a tile not yet in the folder the samples of those there.
    /// - Parameter lines: from the last sample of a row to the east edge.
    /// - Returns: whether that changed it.
    func join(_ tile: inout HGTTile, of cell: DegreeCell, lines: Int) -> Bool {
        let lines = max(1, lines)
        return apply(HGTSeam(of: cell, in: directory, grid, lines: lines), to: &tile, lines: lines, repeating: false)
    }

    /// Gives the samples of a new tile, already in the folder, to those around it. Returns the
    /// tiles changed, and those that could not be written. Under the lock of the folder.
    func share(_ tile: HGTTile, of cell: DegreeCell) throws -> (changed: [DegreeCell], failed: [DegreeCell]) {
        var changed: [DegreeCell] = [], failed: [DegreeCell] = []
        for taker in Self.takers where differs(taker, from: tile, of: cell) {
            let other = cell.offset(north: taker.north, east: taker.east)
            switch try settle(other, repeating: false) {
            case .changed: changed.append(other)
            case .unwritten: failed.append(other)
            case .unchanged: break
            }
        }
        return (changed, failed)
    }

    /// Settles tiles of a map, and the others of it that this changes. An edge with no heights at
    /// all, that no other tile has, gets the last samples again. The folder is locked for a tile at
    /// a time.
    /// - Parameter beforeEach: a stop throws from here.
    func settle(
        _ cells: [DegreeCell],
        of map: [DegreeCell],
        beforeEach: () throws -> Void = {}
    ) throws -> (changed: [DegreeCell], failed: [DegreeCell]) {
        let map = Set(map)
        var left = Set(cells), changed = Set<DegreeCell>(), failed = Set<DegreeCell>()
        func sorted(_ cells: Set<DegreeCell>) -> [DegreeCell] {
            cells.sorted { ($0.lat, $0.lon) < ($1.lat, $1.lon) }
        }
        while !left.isEmpty {
            // From the south: a tile takes a row of the one below.
            let round = sorted(left)
            left = []
            for cell in round {
                try beforeEach()
                switch try HGTFolderLock.holding(directory, { try settle(cell, repeating: true) }) {
                case .changed:
                    changed.insert(cell)
                    left.formUnion(Self.takers.map { cell.offset(north: $0.north, east: $0.east) })
                case .unwritten: failed.insert(cell)
                case .unchanged: break
                }
            }
            left = left.intersection(map).subtracting(failed)
        }
        return (sorted(changed), sorted(failed))
    }

    /// Whether the tile has other heights than `settle` would give it. False without a tile.
    func isUnsettled(_ cell: DegreeCell) -> Bool {
        let lines = steps.linesPastTheSamples(of: cell)
        return differs(cell, from: HGTSeam(of: cell, in: directory, grid, lines: lines), lines: lines, repeating: true)
    }

    func file(of cell: DegreeCell) -> URL { directory.appendingPathComponent(cell.tileName) }

    /// Whether a tile around `cell` has another height at a node of `tile`. A corner may be of a
    /// third tile.
    private func differs(_ taker: (north: Int, east: Int), from tile: HGTTile, of cell: DegreeCell) -> Bool {
        let last = grid.side - 1
        let common: [(theirs: Int, ours: Int)] =
            switch taker {
            case (0, -1):
                (0...last).map {
                    (HGTEdge.east.node($0, grid, inwards: 0), HGTEdge.west.node($0, grid, inwards: 0))
                }
            case (1, 0):
                (0...last).map {
                    (HGTEdge.south.node($0, grid, inwards: 0), HGTEdge.north.node($0, grid, inwards: 0))
                }
            case (1, _): [(HGTEdge.south.node(last, grid, inwards: 0), 0)]
            default: [(last, HGTEdge.south.node(0, grid, inwards: 0))]
            }
        let file = file(of: cell.offset(north: taker.north, east: taker.east))
        guard let held = HGTNodes.read(common.map(\.theirs), of: file, grid) else { return false }
        return zip(held, common).contains { $0 != tile.sample($1.ours) }
    }

    private func settle(_ cell: DegreeCell, repeating: Bool) throws -> HGTSettled {
        let lines = steps.linesPastTheSamples(of: cell), file = file(of: cell)
        let seam = HGTSeam(of: cell, in: directory, grid, lines: lines)
        guard differs(cell, from: seam, lines: lines, repeating: repeating), var tile = HGTTile(file, grid),
            apply(seam, to: &tile, lines: lines, repeating: repeating)
        else { return .unchanged }
        do {
            try FileTools.write(Data(tile.bytes), to: file, through: ElevationPart(of: file).url)
            return .changed
        } catch  where !FileTools.isOutOfSpace(error) {
            // On Windows another program may hold the file open.
            return .unwritten
        }
    }

    private func differs(_ cell: DegreeCell, from seam: HGTSeam, lines: Int, repeating: Bool) -> Bool {
        let file = file(of: cell), nodes = seam.east + seam.south, taken = nodes.filter { $0.sample != nil }
        guard let held = HGTNodes.read(taken.map(\.node), of: file, grid) else { return false }
        if zip(held, taken).contains(where: { $0 != $1.sample }) { return true }
        return repeating
            && seam.gaps(lines: lines, grid).contains { gap in
                let own = gap.own
                guard let held = HGTNodes.read(own.flatMap { [$0.node, $0.far, $0.near] }, of: file, grid) else {
                    return false
                }
                return own.indices.allSatisfy { held[$0 * 3] == 0 }
                    && own.indices.contains { own[$0].sample(far: held[$0 * 3 + 1], near: held[$0 * 3 + 2]) != 0 }
            }
    }

    /// Puts the common nodes in line with the other tiles, and the nodes up to the last sample with
    /// them.
    /// - Returns: whether the tile changed.
    private func apply(_ seam: HGTSeam, to tile: inout HGTTile, lines: Int, repeating: Bool) -> Bool {
        var isChanged = false
        func set(_ node: Int, _ sample: UInt16) {
            guard tile.sample(node) != sample else { return }
            tile.set(node, sample)
            isChanged = true
        }
        for (row, node) in seam.east.enumerated() {
            guard let sample = node.sample, sample != tile.sample(node.node) else { continue }
            set(node.node, sample)
            for line in 1..<lines {
                let between = HGTGapNode(
                    node: HGTEdge.east.node(row, grid, inwards: line),
                    far: node.node,
                    near: node.inner,
                    line: line,
                    lines: lines
                )
                set(between.node, between.sample(far: sample, near: tile.sample(node.inner)))
            }
        }
        for node in seam.south { if let sample = node.sample { set(node.node, sample) } }
        guard repeating else { return isChanged }
        for gap in seam.gaps(lines: lines, grid) where gap.own.allSatisfy({ tile.sample($0.node) == 0 }) {
            for node in gap.nodes {
                set(node.node, node.sample(far: tile.sample(node.far), near: tile.sample(node.near)))
            }
        }
        return isChanged
    }
}

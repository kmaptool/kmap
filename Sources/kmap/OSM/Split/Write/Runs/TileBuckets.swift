import Foundation

/// A block's elements by tile, in the block's order.
struct TileBuckets<Run: ElementRun> {
    private var tiles: TileRuns
    private var runs: [Run] = []
    private var strings: [RunStrings] = []

    init(tiles: Int) {
        self.tiles = TileRuns(tiles: tiles)
    }

    @inline(__always)
    mutating func add(to tile: UInt16, from block: OSMBlock, fill: (inout Run, inout RunStrings) -> Void) {
        let (at, isNew) = tiles.run(for: tile)
        if at == runs.count {
            runs.append(Run())
            strings.append(RunStrings())
        }
        if isNew { strings[at].open(for: block) }
        fill(&runs[at], &strings[at])
        runs[at].tagEnds.append(Int32(runs[at].tags.count))
    }

    func forEachRun(_ body: (_ tile: Int, _ run: Run) -> Void) {
        for at in 0..<tiles.count { body(Int(tiles.tiles[at]), runs[at]) }
    }

    /// Onto fresh storage, as the old went to the writers.
    mutating func clear() {
        for at in 0..<tiles.count { runs[at] = Run() }
        tiles.clear()
    }
}

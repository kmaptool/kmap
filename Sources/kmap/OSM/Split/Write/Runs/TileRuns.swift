import Foundation

/// Which run of a block each tile has.
struct TileRuns {
    /// Only the first `count` are in use.
    private(set) var tiles: [UInt16] = []
    private(set) var count = 0

    /// -1 for a tile with none.
    private var runs: [Int32]

    init(tiles: Int) {
        runs = [Int32](repeating: -1, count: tiles)
    }

    mutating func run(for tile: UInt16) -> (run: Int, isNew: Bool) {
        let held = Int(runs[Int(tile)])
        if held >= 0 { return (held, false) }
        let run = count
        runs[Int(tile)] = Int32(run)
        if run == tiles.count { tiles.append(tile) } else { tiles[run] = tile }
        count += 1
        return (run, true)
    }

    mutating func clear() {
        for run in 0..<count { runs[Int(tiles[run])] = -1 }
        count = 0
    }
}

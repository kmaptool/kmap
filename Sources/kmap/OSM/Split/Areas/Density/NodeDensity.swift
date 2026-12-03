import Foundation

/// Counts nodes by grid cell.
struct NodeDensity: OSMSink {
    /// A larger grid would outweigh what it counts.
    private static let mostCells = 64 << 20

    let wantedParts: OSMParts = .nodes
    private(set) var total = 0

    /// Nodes outside these are not counted; with none, every node is.
    private let clips: [GridRect]
    private let ground: GridRect
    /// Over `ground`; empty where `counts` stands in.
    private var grid: [Int32] = []
    private var counts: [Int64: Int32] = [:]

    init(clips: [GridRect] = []) {
        self.clips = clips
        var ground = GridRect.nothing
        for clip in clips { ground.extend(by: clip) }
        self.ground = ground
        let cells = ground.rows * ground.columns
        if cells > 0, cells <= Self.mostCells { grid = [Int32](repeating: 0, count: cells) }
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        let latCell = MapUnits.of(lat) >> MapUnits.gridShift
        let lonCell = MapUnits.of(lon) >> MapUnits.gridShift
        guard clips.isEmpty || clips.contains(where: { $0.contains(lat: latCell, lon: lonCell) }) else { return }
        if grid.isEmpty {
            counts[Self.key(latCell, lonCell), default: 0] += 1
        } else {
            grid[Int(latCell - ground.minLat) * ground.columns + Int(lonCell - ground.minLon)] += 1
        }
        total += 1
    }

    mutating func merge(_ other: NodeDensity) {
        assert(other.grid.count == grid.count, "counted over different ground")
        for i in grid.indices { grid[i] &+= other.grid[i] }
        counts.merge(other.counts, uniquingKeysWith: +)
        total += other.total
    }

    func forEachCell(_ body: (_ lat: Int32, _ lon: Int32, _ nodes: Int32) -> Void) {
        for (at, nodes) in grid.enumerated() where nodes > 0 {
            body(ground.minLat + Int32(at / ground.columns), ground.minLon + Int32(at % ground.columns), nodes)
        }
        for (key, nodes) in counts {
            body(Int32(truncatingIfNeeded: key >> 32), Int32(truncatingIfNeeded: key), nodes)
        }
    }

    private static func key(_ latCell: Int32, _ lonCell: Int32) -> Int64 {
        (Int64(latCell) << 32) | Int64(UInt32(bitPattern: lonCell))
    }
}

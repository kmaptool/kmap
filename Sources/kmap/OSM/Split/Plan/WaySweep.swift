import Foundation

/// The first read of ways and relations: which tiles each touches.
///
/// Of an object in several inputs the first copy counts, as that is the one written.
struct WaySweep {
    private typealias Relation = (id: Int64, record: RelationRecord)

    private static let expectedWays = 1 << 20

    var sets = TileSets()
    private(set) var ways = WayTiles(one: IDTable(expecting: expectedWays))
    private(set) var relations: [Int64: RelationRecord] = [:]

    private init() {}

    /// Those beyond the map aside.
    var spanningCount: Int { ways.several.values.reduce(0) { $0 + ($1 == TileSets.empty ? 0 : 1) } }

    static func read(_ inputs: SplitInputs, nodes: NodeAreas, report: ProgressReport = .silent) throws -> WaySweep {
        var sweep = WaySweep()
        let firstCounts = inputs.count > 1
        var pending: [Relation] = []
        for index in inputs.indices {
            try inputs.reader(index, reporting: report).readInOrder(make: { WayScan(nodes: nodes) }) { scan in
                sweep.take(scan, firstCounts: firstCounts)
                pending.append(contentsOf: scan.relations)
                scan.clear()
            }
            sweep.ways.one.endFile()
        }
        let disagreeing = sweep.ways.one.seal()
        if firstCounts { sweep.settle(disagreeing) }
        // Only now: a relation can hold a way of another input.
        for (id, record) in sweep.resolved(pending) where !firstCounts || sweep.relations[id] == nil {
            sweep.relations[id] = record
        }
        return sweep
    }

    /// Handed over rather than copied.
    mutating func takeSpanning() -> [Int64: Int32] {
        var taken: [Int64: Int32] = [:]
        swap(&taken, &ways.several)
        return taken
    }

    private mutating func take(_ scan: WayScan, firstCounts: Bool) {
        for (id, target) in scan.ways {
            switch target {
            case .one(let tile):
                ways.one.append(id, tile)
            case .span(let span) where scan.spans[Int(span)].isEmpty:
                // 1 input writes such a way nowhere without being told.
                if firstCounts { ways.one.append(id, WayTiles.nowhere) }
            case .span(let span):
                ways.one.append(id, WayTiles.spans)
                if firstCounts, ways.several[id] != nil { continue }
                ways.several[id] = sets.intern(scan.spans[Int(span)])
            }
        }
    }

    /// Holds ways with copies in different tiles to the first, which the table now gives.
    private mutating func settle(_ disagreeing: [Int64]) {
        for id in disagreeing {
            switch ways.one.value(for: id) {
            case WayTiles.spans: break
            case WayTiles.nowhere: ways.several[id] = TileSets.empty
            default: ways.several[id] = nil
            }
        }
    }

    /// With the tiles of their ways.
    private func resolved(_ pending: [Relation]) -> [Relation] {
        let ways = ways, sets = sets
        return Lanes.map(pending.count, lanes: Machine.workers) { at in
            var (id, record) = pending[at]
            for way in record.memberWays where !ways.insert(tilesOf: way, into: &record.directTiles, named: sets) {
                record.hasMissingMember = true
            }
            return (id, record)
        }
    }
}

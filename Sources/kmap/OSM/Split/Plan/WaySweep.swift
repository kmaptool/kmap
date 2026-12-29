import Foundation

/// The first read of ways and relations: which tiles each touches.
///
/// Of a repeated object 1 copy counts, see `SplitInputs.lastStands`.
struct WaySweep {
    private typealias Relation = (id: Int64, record: RelationRecord)

    private static let expectedWays = 1 << 20

    var sets = TileSets()
    private(set) var ways = WayTiles(one: IDTable(expecting: expectedWays))
    /// The ways among `ways.several` that may cross more tiles than they have a node in.
    private(set) var spans: [Int64: WaySpan] = [:]
    private(set) var relations: [Int64: RelationRecord] = [:]
    /// The tiles of ways in 1 tile that have a copy elsewhere.
    private(set) var repeated: [Int64: UInt16] = [:]

    private init() {}

    /// Without those beyond the map.
    var spanningCount: Int { ways.several.values.reduce(0) { $0 + ($1 == TileSets.empty ? 0 : 1) } }

    static func read(_ inputs: SplitInputs, nodes: NodeAreas, report: ProgressReport = .silent) throws -> WaySweep {
        var sweep = WaySweep()
        var pending: [Relation] = []
        for index in inputs.indices {
            try inputs.reader(index, reporting: report).readInOrder(make: { WayScan(nodes: nodes) }) { scan in
                sweep.take(scan, lastStands: inputs.lastStands)
                pending.append(contentsOf: scan.relations)
                scan.clear()
            }
            sweep.ways.one.endFile()
        }
        let disagreeing = sweep.ways.one.seal()
        sweep.settle(disagreeing)
        // Only now, as a relation may have a way of another input.
        for (id, record) in sweep.resolved(pending) where inputs.lastStands || sweep.relations[id] == nil {
            sweep.relations[id] = record
        }
        return sweep
    }

    /// Handed over, not copied.
    mutating func takeSpanning() -> [Int64: Int32] {
        var taken: [Int64: Int32] = [:]
        swap(&taken, &ways.several)
        return taken
    }

    private mutating func take(_ scan: WayScan, lastStands: Bool) {
        for (id, extent) in scan.ways {
            switch extent {
            case .one(let tile):
                ways.one.append(id, tile)
            case .near(let tile):
                ways.one.append(id, WayTiles.near(tile))
            case .span(let span) where scan.spans[Int(span)].isNowhere:
                ways.one.append(id, AreaNames.outside(on: scan.spans[Int(span)].sides))
            case .span(let span):
                ways.one.append(id, WayTiles.spans)
                if !lastStands, ways.several[id] != nil { continue }
                let found = scan.spans[Int(span)]
                ways.several[id] = sets.intern(found.tiles)
                spans[id] = found.mayCrossMore ? found : nil
            }
        }
    }

    /// Sets the tiles of ways with copies in different tiles by the valid copy, which is in the
    /// table now.
    private mutating func settle(_ disagreeing: [Int64]) {
        for id in disagreeing {
            guard ways.one.value(for: id) != WayTiles.spans else { continue }
            ways.several[id] = nil
            spans[id] = nil
            switch ways.place(of: id) {
            case .tile(let tile), .near(let tile): repeated[id] = tile
            case .beyond: ways.several[id] = TileSets.empty
            case .absent, .set: break
            }
        }
    }

    /// With the tiles of their ways.
    private func resolved(_ pending: [Relation]) -> [Relation] {
        let ways = ways, sets = sets
        return Lanes.map(pending.count, lanes: Workers.besideIO) { at in
            var (id, record) = pending[at]
            for way in record.memberWays { record.take(way: ways.place(of: way), named: sets) }
            return (id, record)
        }
    }
}

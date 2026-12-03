import Foundation

/// Writes the tiles. Objects are handed over in file order, as the first copy of a repeat
/// counts.
struct TileOutput {
    private enum Step { case nodes, ways, finish }

    /// Weighted by seconds on Germany.
    private static let course = ProgressCourse<Step>([(.nodes, 20.7), (.ways, 17.3), (.finish, 1.2)])
    /// The input and the console.
    private static let otherOpenFiles = 64

    let inputs: SplitInputs
    let nodes: NodeAreas
    let plan: SplitPlan
    let log: (String) -> Void

    /// Repeats between several inputs are dropped 1 by 1.
    private var isBucketed: Bool { inputs.count == 1 }

    /// A split that fails leaves no tile.
    func write(
        _ areas: [TileArea],
        to directory: URL,
        mapID: Int,
        report: ProgressReport = .silent
    ) throws -> [SplitTile] {
        Machine.allowOpenFiles(areas.count + Self.otherOpenFiles)
        var writers: [TileWriter] = []
        do {
            for (index, area) in areas.enumerated() {
                let url = directory.appendingPathComponent("\(mapID + index).osm.pbf")
                writers.append(try TileWriter(url: url, area: area))
            }
            try writeNodes(into: writers, report: report.part(.nodes, of: Self.course))
            if Measured.reported {
                log(String(format: "  nodes written, up to %@", Fmt.bytes(Machine.memoryInUse())))
            }
            try writeWaysAndRelations(into: writers, report: report.part(.ways, of: Self.course))
            try Self.finish(writers, report: report.part(.finish, of: Self.course))
        } catch {
            for writer in writers { FileTools.removeIfPresent(writer.url) }
            throw error
        }
        return zip(areas, writers).enumerated().map { index, tile in
            SplitTile(mapID: String(mapID + index), area: tile.0, nodes: tile.1.nodeCount)
        }
    }

    private func writeNodes(into writers: [TileWriter], report: ProgressReport) throws {
        var repeats = NodeRepeats(nodes.table, inputs: inputs.count)
        let isBucketed = isBucketed
        for index in inputs.indices {
            repeats.start(file: index)
            try inputs.reader(index, reporting: report).readInOrder(
                make: { NodeWritePass(nodes: nodes, plan: plan, tiles: writers.count, isBucketed: isBucketed) }
            ) { pass in
                pass.buckets.forEachRun { writers[$0].add(nodes: $1) }
                for (node, target) in pass.singles where !repeats.isRepeat(node.id) {
                    switch target {
                    case .one(let tile): writers[Int(tile)].add(node)
                    case .span(let span): for tile in pass.spans[Int(span)] { writers[Int(tile)].add(node) }
                    }
                }
                try Self.throwFirstFailure(of: writers)
            }
        }
    }

    private func writeWaysAndRelations(into writers: [TileWriter], report: ProgressReport) throws {
        let plannedWays = IDFilter(Array(plan.wayTiles.keys))
        let isBucketed = isBucketed
        var seenWays: Set<Int64> = [], seenRelations: Set<Int64> = []
        for index in inputs.indices {
            try inputs.reader(index, reporting: report).readInOrder(
                make: {
                    WayWritePass(
                        nodes: nodes,
                        plan: plan,
                        plannedWays: plannedWays,
                        tiles: writers.count,
                        isBucketed: isBucketed
                    )
                }
            ) { pass in
                pass.buckets.forEachRun { writers[$0].add(ways: $1) }
                for (way, target) in pass.singles where seenWays.insert(way.id).inserted {
                    switch target {
                    case .one(let tile): writers[Int(tile)].add(way)
                    case .set(let set): for tile in plan.sets[Int(set)] { writers[Int(tile)].add(way) }
                    }
                }
                for (relation, set) in pass.relations {
                    if !isBucketed, !seenRelations.insert(relation.id).inserted { continue }
                    for tile in plan.sets[set] { writers[Int(tile)].add(relation) }
                }
                try Self.throwFirstFailure(of: writers)
            }
        }
    }

    private static func finish(_ writers: [TileWriter], report: ProgressReport) throws {
        let finished = Counter()
        // Each lane has its own writer.
        nonisolated(unsafe) let writers = writers
        let failures = Lanes.map(writers.count, lanes: writers.count) { index -> Error? in
            defer { report(Double(finished.incremented()) / Double(writers.count)) }
            do { try writers[index].finish() } catch { return error }
            return nil
        }
        if let failure = failures.lazy.compactMap({ $0 }).first { throw failure }
    }

    /// A full disk ends the sweep early.
    private static func throwFirstFailure(of writers: [TileWriter]) throws {
        for writer in writers {
            if let failure = writer.failure { throw failure }
        }
    }
}

import Foundation

/// Spreads the tiles of ways onto their nodes.
enum NodeSpread {
    private enum Step { case lanes, absorb, settle }

    /// Weighted by seconds on Germany.
    private static let course = ProgressCourse<Step>([(.lanes, 4.3), (.absorb, 1.0), (.settle, 7.1)])

    static func spread(
        _ wayTiles: [Int64: Int32],
        refs: [Int64: [Int64]],
        adding extra: inout ExtraTilesBuilder,
        naming sets: inout TileSets,
        report: ProgressReport = .silent
    ) -> ExtraTiles {
        let count = min(Machine.workers, wayTiles.count)
        if count > 1 {
            var lanes = lanes(of: wayTiles, refs: refs, count: count)
            extra.reserve(lanes.reduce(0) { $0 + $1.count })
            for at in lanes.indices {
                extra.add(sorted: lanes[at])
                // Released at once: together the lanes hold every pair again.
                lanes[at] = []
                report(course.position(.absorb, at: Double(at + 1) / Double(lanes.count)))
            }
        } else {
            // 1 lane would only hold every pair twice.
            for (way, set) in wayTiles {
                for node in refs[way] ?? [] { extra.add(node, set: set) }
            }
        }
        report(course.position(.settle))
        let built = extra.build(naming: &sets)
        report(1)
        return built
    }

    private static func lanes(of wayTiles: [Int64: Int32], refs: [Int64: [Int64]], count: Int) -> [[NodeSet]] {
        let ways = Array(wayTiles)
        let chunk = (ways.count + count - 1) / count
        return Lanes.map(count, lanes: count) { lane in
            var pairs: [NodeSet] = []
            for (way, set) in ways[min(lane * chunk, ways.count)..<min((lane + 1) * chunk, ways.count)] {
                guard let nodes = refs[way] else { continue }
                for node in nodes { pairs.append(NodeSet(node: node, set: set)) }
            }
            pairs.sort { $0.node < $1.node }
            return pairs
        }
    }
}

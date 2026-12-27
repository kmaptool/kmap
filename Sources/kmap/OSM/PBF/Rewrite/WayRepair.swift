import Foundation

struct WayRepair {
    let tables: RewriteTables

    /// Nil where they are the same.
    func refs(of run: WayRun, _ at: Int) -> [Int64]? {
        let range = run.refRange(at: at)
        var refs: [Int64]?
        // A fence, a building or an area keeps its own node.
        if tables.hasMerges, run.refs[range].contains(where: { tables.merged($0) != nil }),
            run.pairs(at: at).contains(where: RouteTags.follow) || tables.routeOutlines.contains(run.rows[at].id)
        {
            refs = run.refs[range].map { tables.merged($0) ?? $0 }
        }
        if let inserts = tables.inserts(into: run.rows[at].id) {
            refs = put(inserts, into: refs ?? Array(run.refs[range]), mapped: run.refs[range])
        }
        return refs.map(Self.withoutRepeats)
    }

    /// Nodes side by side that a merge made 1 are listed once.
    private static func withoutRepeats(_ refs: [Int64]) -> [Int64] {
        refs.indices.filter { $0 == 0 || refs[$0] != refs[$0 - 1] }.map { refs[$0] }
    }

    /// `mapped` is the refs before the merges, as in the plan. The last place goes first, so that
    /// the others stay valid.
    private func put(_ inserts: [WayInsert], into refs: [Int64], mapped: ArraySlice<Int64>) -> [Int64] {
        let found = inserts.compactMap { insert -> (at: Int, insert: WayInsert)? in
            insert.start(in: mapped).map { ($0 - mapped.startIndex, insert) }
        }
        var refs = refs
        for (at, insert) in found.sorted(by: { ($0.at, $0.insert.place) > ($1.at, $1.insert.place) }) {
            refs.insert(tables.merged(insert.node) ?? insert.node, at: insert.place == .before ? at : at + 1)
        }
        return refs
    }
}

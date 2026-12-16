import Foundation

struct WayRepair {
    let tables: RewriteTables

    /// Nil where they are the same.
    func refs(of run: WayRun, _ at: Int) -> [Int64]? {
        let range = run.refRange(at: at)
        var refs: [Int64]?
        // A fence, a building or an area keeps its own node.
        if tables.hasMerges, run.refs[range].contains(where: { tables.merged($0) != nil }),
            Self.isRoute(run.pairs(at: at))
        {
            refs = run.refs[range].map { tables.merged($0) ?? $0 }
        }
        guard let inserts = tables.inserts(into: run.rows[at].id) else { return refs }
        return put(inserts, into: refs ?? Array(run.refs[range]), mapped: run.refs[range])
    }

    private static func isRoute(_ tags: [(String, String)]) -> Bool {
        tags.contains { key, value in
            switch key {
            case "highway": true
            case "route": value == "ferry"
            case "man_made": value == "pier" || value == "jetty"
            case "railway", "public_transport": value == "platform"
            default: false
            }
        }
    }

    /// `mapped` is the refs before the merges, as in the plan. The last place goes first, so that
    /// the others stay valid.
    private func put(_ inserts: [WayInsert], into refs: [Int64], mapped: ArraySlice<Int64>) -> [Int64] {
        let found = inserts.compactMap { insert -> (at: Int, insert: WayInsert)? in
            let places = mapped.indices.filter { mapped[$0] == insert.anchor }
            guard insert.occurrence < places.count else { return nil }
            return (places[insert.occurrence] - mapped.startIndex, insert)
        }
        var refs = refs
        for (at, insert) in found.sorted(by: { ($0.at, $0.insert.along) > ($1.at, $1.insert.along) }) {
            refs.insert(tables.merged(insert.node) ?? insert.node, at: insert.along < 0 ? at : at + 1)
        }
        return refs
    }
}

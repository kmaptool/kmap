import Foundation

struct NodeRun: ElementRun {
    var rows: [NodeRow] = []
    var tags: [Int32] = []
    var strings: [String] = []

    init() {}

    init(_ nodes: [PBFNode]) {
        for node in nodes {
            for (key, value) in node.tags { add(key, value) }
            append(node.id, node.lat, node.lon)
        }
    }

    static func ascending(_ slices: [NodeRun.Slice]) -> [NodeRun.Slice] {
        if isAscending(slices) { return slices }
        let sorted = NodeRun(slices.flatMap { $0.run.nodes($0.range) }.sorted { $0.id < $1.id })
        return [(sorted, sorted.rows.indices)]
    }

    func nodes(_ range: Range<Int>) -> [PBFNode] {
        range.map { PBFNode(id: rows[$0].id, lat: rows[$0].lat, lon: rows[$0].lon, tags: pairs(at: $0)) }
    }

    mutating func append(_ id: Int64, _ lat: Double, _ lon: Double) {
        rows.append(NodeRow(id: id, lat: lat, lon: lon, tagEnd: Int32(tags.count)))
    }

    mutating func appendRow(of run: Self, at: Int) {
        append(run.rows[at].id, run.rows[at].lat, run.rows[at].lon)
    }

    mutating func append(_ run: Self, _ range: Range<Int>) {
        guard !range.isEmpty else { return }
        let from = run.tagRange(at: range.lowerBound).lowerBound
        let shift = Int32(tags.count - from)
        tags.append(contentsOf: run.tags[from..<run.tagRange(at: range.upperBound - 1).upperBound])
        rows.reserveCapacity(run.count)
        for row in run.rows[range] {
            rows.append(NodeRow(id: row.id, lat: row.lat, lon: row.lon, tagEnd: row.tagEnd + shift))
        }
    }

    private static func isAscending(_ slices: [NodeRun.Slice]) -> Bool {
        var last = Int64.min
        for (run, range) in slices {
            for row in run.rows[range] {
                if row.id <= last { return false }
                last = row.id
            }
        }
        return true
    }
}

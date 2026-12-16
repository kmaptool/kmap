import Foundation

struct WayRun: ElementRun {
    var rows: [WayRow] = []
    var refs: [Int64] = []
    var tags: [Int32] = []
    var strings: [String] = []

    init() {}

    init(_ ways: [PBFWay]) {
        for way in ways {
            for (key, value) in way.tags { add(key, value) }
            append(way.id, way.refs[...])
        }
    }

    func refRange(at: Int) -> Range<Int> {
        (at == 0 ? 0 : Int(rows[at - 1].refEnd))..<Int(rows[at].refEnd)
    }

    mutating func append(_ id: Int64, _ way: ArraySlice<Int64>) {
        refs.append(contentsOf: way)
        rows.append(WayRow(id: id, refEnd: Int32(refs.count), tagEnd: Int32(tags.count)))
    }

    mutating func appendRow(of run: Self, at: Int) {
        append(run.rows[at].id, run.refs[run.refRange(at: at)])
    }

    mutating func append(_ run: Self, _ range: Range<Int>) {
        guard !range.isEmpty else { return }
        let last = range.upperBound - 1
        let tag = run.tagRange(at: range.lowerBound).lowerBound, ref = run.refRange(at: range.lowerBound).lowerBound
        let tagShift = Int32(tags.count - tag), refShift = Int32(refs.count - ref)
        tags.append(contentsOf: run.tags[tag..<run.tagRange(at: last).upperBound])
        refs.append(contentsOf: run.refs[ref..<run.refRange(at: last).upperBound])
        rows.reserveCapacity(run.count)
        for row in run.rows[range] {
            rows.append(WayRow(id: row.id, refEnd: row.refEnd + refShift, tagEnd: row.tagEnd + tagShift))
        }
    }
}

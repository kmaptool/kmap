@testable import kmap

enum RunContents {
    static func ways(_ run: WayRun, _ range: Range<Int>) -> [PBFWay] {
        range.map { PBFWay(id: run.rows[$0].id, refs: Array(run.refs[run.refRange(at: $0)]), tags: run.pairs(at: $0)) }
    }
}

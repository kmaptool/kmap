import Foundation

/// Elements in columns, their tags numbered among the run's own strings.
protocol ElementRun {
    var count: Int { get }
    var tagEnds: [Int32] { get set }
    var tags: [Int32] { get set }
    var strings: [String] { get set }

    init()

    /// Everything of element `at` but its tags.
    mutating func appendBody(of run: Self, at: Int)
}

extension ElementRun {
    func tagRange(at: Int) -> Range<Int> {
        (at == 0 ? 0 : Int(tagEnds[at - 1]))..<Int(tagEnds[at])
    }
}

extension PBFWriter.NodeChunk: ElementRun {
    mutating func appendBody(of run: Self, at: Int) {
        ids.append(run.ids[at])
        lats.append(run.lats[at])
        lons.append(run.lons[at])
    }
}

extension PBFWriter.WayChunk: ElementRun {
    mutating func appendBody(of run: Self, at: Int) {
        ids.append(run.ids[at])
        refs.append(contentsOf: run.refs[(at == 0 ? 0 : Int(run.refEnds[at - 1]))..<Int(run.refEnds[at])])
        refEnds.append(Int32(refs.count))
    }
}

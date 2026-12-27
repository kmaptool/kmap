import Foundation

/// Finds the way each barrier is on, and the ends of the via ferrata routes.
struct BarrierScan {
    /// Weighted by seconds on Germany.
    private enum Step: Hashable, Sendable {
        case outlines, ways
    }

    private static let course = ProgressCourse<Step>([(.outlines, 1), (.ways, 14.1)])

    let url: URL
    var shouldStop: () -> Bool = { false }
    var progress = ProgressReport.silent

    /// Every barrier is in the result, one on no way as `none`.
    func tags() throws -> BarrierTags {
        var outlines = BarrierOutlines()
        try reader(.outlines).readInOrder(make: { BarrierOutlines() }) { outlines.absorb(&$0) }
        var index = BarrierIndex()
        while true {
            if let tags = try tags(&index, outlines: outlines.kinds) { return tags }
        }
    }

    /// Nil where a barrier came after a way. The index has it from then on. Nearly every PBF has
    /// its nodes first.
    private func tags(_ index: inout BarrierIndex, outlines: [Int64: BarrierWayKind]) throws -> BarrierTags? {
        var hadWays = false, isLate = false
        var on: [Int64: BarrierWayKind] = [:]
        var ends = FerrataEndsTally()
        try reader(.ways)
            .readInOrder(make: { BarrierBlock(outlines: outlines) }) { block in
                ends.add(block.ferratas)
                if hadWays, !block.barriers.allSatisfy(index.holds) { isLate = true }
                index.add(block.barriers)
                hadWays = hadWays || !block.wayKinds.isEmpty
                for (refs, kind) in block.wayKinds {
                    for ref in block.wayRefs[refs] where index.holds(ref) {
                        if kind > on[ref] ?? .none { on[ref] = kind }
                    }
                }
                block.clear()
            }
        if isLate { return nil }
        var tags = BarrierTags(ferratas: ends)
        tags.kinds.reserveCapacity(index.ids.count)
        for id in index.ids { tags.kinds[id] = on[id] ?? BarrierWayKind.none }
        return tags
    }

    private func reader(_ step: Step) -> PBFReader {
        PBFReader(url: url, shouldStop: shouldStop, progress: progress.part(step, of: Self.course))
    }
}

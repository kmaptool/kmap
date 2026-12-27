import Foundation

/// The lines of the build log about the pass.
struct AnnotateReport {
    let scanned: AnnotateScanResults
    /// Metres.
    let radius: Double

    var repairLines: [String] {
        let plan = scanned.repair.plan
        let joined = plan.verdicts.filter(\.verdict.isRepair).reduce(0) { $0 + $1.count }
        let reach = String(format: "%.1f m", radius)
        return [
            "joined \(joined) disconnected road end(s);"
                + " road ends within \(reach) of another road: \(scanned.repair.found)"
        ]
            + plan.verdicts.filter { $0.verdict != .joined }.map { verdict, count in
                "  \(verdict.isRepair ? "" : "left as mapped, ")\(verdict): \(count)"
            }
            + (plan.united > 0
                ? ["merged the nodes of \(plan.united) crossing(s) mapped with a separate node on each road"] : [])
            + (plan.attached > 0 ? ["joined \(plan.attached) node(s) on the line of another road to that road"] : [])
            + (plan.crossed > 0 ? ["joined \(plan.crossed) crossing(s) mapped without a common node"] : [])
    }

    func lines(of tally: RewriteTally, contourFiles: Int) -> [String] {
        var kinds: [String: Int] = [:]
        for kind in scanned.barriers.kinds.values { kinds[kind.word, default: 0] += 1 }
        var lines = [
            "annotated \(tally.barriers) barrier node(s): "
                + kinds.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        ]
        func add(_ count: Int, _ line: String) {
            if count > 0 { lines.append(line) }
        }
        add(tally.ferrataEnds, "marked \(tally.ferrataEnds) via ferrata end(s)")
        add(tally.contourBlocks, "folded \(contourFiles) contour file(s) in, \(tally.contourBlocks) block(s)")
        add(
            tally.droppedDescriptions,
            "dropped \(tally.droppedDescriptions) description(s) that only repeated the name"
        )
        add(tally.repeatedVenues, "marked \(tally.repeatedVenues) area(s) that repeat an enclosing venue")
        add(tally.venueContacts, "  address or phone of these areas added to \(tally.venueContacts) place(s)")
        add(
            tally.renamed,
            "named \(tally.renamed) object(s) another way: the code page has no letters for their own name"
        )
        return lines
    }
}

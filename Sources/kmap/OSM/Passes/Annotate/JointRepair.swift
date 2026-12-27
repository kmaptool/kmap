/// The repairs of the regions of a map together. An object on a border is in 2 extracts, and the
/// splitter takes the copy of the first one, so each copy gets the changes of all.
struct JointRepair {
    private let parts: [RepairScanResult]
    private var all = RepairPlan()

    /// - Parameters:
    ///   - parts: by region.
    ///   - changes: of all the regions, as they were planned.
    init(_ parts: [RepairScanResult], changes: [RepairChange]) {
        self.parts = parts
        for change in changes {
            all.apply(change)
            all.record(change)
        }
        all.finish()
        for part in parts { all.routeOutlines.formUnion(part.plan.routeOutlines) }
    }

    /// The changes to the extract of a region. The new nodes and links of the others are in their
    /// own extracts.
    func share(of region: Int) -> RepairScanResult {
        var share = parts[region]
        let own = share.plan
        share.plan = all
        share.plan.landings = own.landings
        share.plan.bridges = own.bridges
        for at in own.bridges.indices { share.plan.bridges[at].end = all.standing(own.bridges[at].end) }
        share.plan.counts = own.counts
        share.plan.united = own.united
        share.plan.attached = own.attached
        share.plan.crossed = own.crossed
        share.plan.decisions = own.decisions
        return share
    }
}

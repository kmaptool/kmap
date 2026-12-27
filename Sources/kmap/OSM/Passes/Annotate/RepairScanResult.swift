import Foundation

/// Without the network, which takes gigabytes.
struct RepairScanResult {
    var plan = RepairPlan()
    /// For the next region.
    var judged: [Int64] = []

    /// The ends within reach of another line.
    var found: Int { plan.decisions.count }
    var handedOn: RegionRepairs { RegionRepairs(changes: plan.changes, judged: judged) }
}

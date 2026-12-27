/// 2 ends that are 1 node now.
struct RepairMerge: Sendable {
    let gone: Int64
    let kept: Int64
    /// A barrier stays on its road.
    let isBarrier: Bool
    /// The nodes of the ways at the 2 ends, of which the next extract may lack one.
    let ways: [[Int64]]
}

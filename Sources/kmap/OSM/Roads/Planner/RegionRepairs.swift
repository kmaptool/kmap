/// What the regions planned before hand on.
struct RegionRepairs: Sendable {
    var changes: [RepairChange] = []
    /// The nodes of the ends that are not judged again. Sorted. None of a region that failed or has
    /// no outline.
    var judged: [Int64] = []

    static func + (one: Self, other: Self) -> Self {
        RegionRepairs(changes: one.changes + other.changes, judged: IDSort.unique(of: [one.judged, other.judged]))
    }
}

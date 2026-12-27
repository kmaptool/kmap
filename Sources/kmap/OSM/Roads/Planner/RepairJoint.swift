/// A node of a segment as it is now: an end of it, or one put into it.
struct RepairJoint {
    let ref: Int64
    let place: (lat: Double, lon: Double)
    /// Along the segment as mapped, 0 to 1.
    let along: Double
}

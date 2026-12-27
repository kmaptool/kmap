/// A node put into a way.
struct PlannedInsert {
    /// The number of the first point of the segment in its way.
    let segment: Int32
    let place: InsertPlace
    let node: Int64
    /// Where the node stays.
    let at: (lat: Double, lon: Double)
}

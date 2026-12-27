/// 2 roads that pass over each other and have no common node there.
struct RoadCrossing {
    /// The segments, by the number of the first point. The way of the first has the lower number.
    let first: (way: Int32, segment: Int32)
    let other: (way: Int32, segment: Int32)
    let place: (lat: Double, lon: Double)
}

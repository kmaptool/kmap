/// A multipolygon that is an obstacle or a route. The tags of its ways may not have it.
struct RoadOutline {
    let obstacle: ObstacleKind?
    /// The value of the tag, the metres and the level of the obstacle.
    let word: String
    let height: Float
    let level: Int32
    let followsMerges: Bool
    let isRouted: Bool
    let members: MultipolygonMembers

    /// A route is round the outer ring only.
    var ways: [Int64] { obstacle == nil ? members.outers : members.ways }
}

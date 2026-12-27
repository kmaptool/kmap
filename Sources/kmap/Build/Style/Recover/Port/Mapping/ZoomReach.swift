/// The resolutions a number of ours is drawn at.
struct ZoomReach: Hashable {
    /// `PortThresholds.everyZoom` for a rule with no band.
    let finest: Int
    let coarsest: Int

    func covers(_ other: ZoomReach) -> Bool { finest >= other.finest && coarsest <= other.coarsest }

    func distance(to other: ZoomReach) -> Int { abs(finest - other.finest) + abs(coarsest - other.coarsest) }
}

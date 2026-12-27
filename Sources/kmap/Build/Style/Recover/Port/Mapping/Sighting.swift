/// What a number of theirs draws of a meaning.
struct Sighting {
    var count = 0
    /// The length of lines, the ground of areas.
    var extent = 0.0

    /// How much of the objects it draws. A line is cut and joined by its number, so its pieces are
    /// not counted.
    func amount(_ kind: MapElementKind) -> Double { kind == .line ? extent : Double(count) }

    /// What settles a number that 2 meanings share.
    func weight(_ kind: MapElementKind) -> Double { kind == .point ? Double(count) : extent }

    /// Whether it is most of what the other is beside it: points by their number, areas by the ground,
    /// as a map leaves out the smallest, lines by either.
    func isMost(beside other: Sighting, _ kind: MapElementKind) -> Bool {
        kind != .point && extent > 0 && extent >= PortThresholds.most * other.extent
            || kind != .polygon && count > 0 && Double(count) >= PortThresholds.most * Double(other.count)
    }

    /// The same by the count or by the extent.
    func isMost(beside other: Sighting) -> Bool { isMost(beside: other, .line) }

    static func - (one: Sighting, other: Sighting) -> Sighting {
        Sighting(count: one.count - other.count, extent: one.extent - other.extent)
    }

    mutating func add(_ other: Sighting) {
        count += other.count
        extent += other.extent
    }
}

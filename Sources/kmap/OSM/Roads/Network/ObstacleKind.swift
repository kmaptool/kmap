import Foundation

/// The raw values up to 6 are those of `obstacle_kind()` in the reference Python tool.
enum ObstacleKind: UInt8 {
    /// Round a plot, not crossed at any height.
    case fence = 0
    case building = 1
    case cliff = 2
    case ravine = 3
    /// A river or a canal. A stream is no obstacle to a walker.
    case water = 4
    case embankment = 5
    /// A kerb, a guard rail, a chain. A link over it has a sign.
    case barrier = 6
    /// Crossed only where a crossing is mapped.
    case railway = 7

    /// The barriers that shut a way. An end at one is not joined.
    static let gates: Set<String> = ["gate", "lift_gate", "swing_gate", "sliding_gate", "wicket_gate", "turnstile"]

    private static let unwalled: Set<String> = ["no", "roof", "carport"]
    private static let fences: Set<String> = ["fence", "wall", "hedge", "city_wall", "hedge_bank"]
    private static let cliffs: Set<String> = ["cliff", "arete"]
    private static let ravines: Set<String> = ["gully", "gorge", "sinkhole"]
    private static let waters: Set<String> = ["river", "canal"]
    private static let embankments: Set<String> = ["embankment", "pier", "breakwater"]

    /// With trains. Trams share the street, and a disused line is a path at most.
    private static let railways: Set<String> = [
        "rail", "light_rail", "narrow_gauge", "subway", "funicular", "preserved"
    ]

    var isImpassable: Bool { self == .fence || self == .building || self == .railway }

    /// The impassable kinds first: rails on an embankment are rails. Nil for a way that is no obstacle.
    static func of(
        barrier: String?,
        natural: String?,
        waterway: String?,
        manMade: String?,
        building: String?,
        railway: String?
    ) -> ObstacleKind? {
        if let barrier, fences.contains(barrier) { return .fence }
        if let building, !unwalled.contains(building) { return .building }
        if let railway, railways.contains(railway) { return .railway }
        if barrier != nil { return .barrier }
        if let natural, cliffs.contains(natural) { return .cliff }
        if let natural, ravines.contains(natural) { return .ravine }
        if let waterway, waters.contains(waterway) { return .water }
        if let manMade, embankments.contains(manMade) { return .embankment }
        return nil
    }
}

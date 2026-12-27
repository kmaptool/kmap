import Foundation

/// Ways of different levels do not meet, but where one of them ends.
enum RoadLevel {
    /// Of `tunnel`: a passage through a building, at street level.
    static let buildingPassage = "building_passage"

    /// Without any of the tags.
    static let ground: Int32 = 0

    private static let furthestLayer: Int32 = 1000
    /// The 2 low bits of a level are the flags of a bridge and a tunnel.
    private static let perLayer: Int32 = 4
    private static let bridge: Int32 = 2
    private static let tunnel: Int32 = 1

    /// Whether an obstacle of a level is in the way of a road of another. A fence on a bridge often
    /// has no tag of it, so the flag of a bridge does not count.
    static func meets(_ obstacle: Int32, _ road: Int32) -> Bool { obstacle & ~bridge == road & ~bridge }

    /// Whether a railway is in the way of a road. Its bridges and tunnels have tags of their own.
    /// Without them both are on the ground whatever the layer, as a line in a cutting.
    static func meets(railway: Int32, _ road: Int32) -> Bool {
        railway == road || (railway | road) & (bridge | tunnel) == 0
    }

    /// Whether a way of 1 level may end on the middle of one of another. A line that is no bridge
    /// and no tunnel is on the ground whatever its layer, and so are the ends of a bridge. A tunnel
    /// may end under it.
    static func mayEnd(_ level: Int32, on line: Int32) -> Bool {
        level & tunnel == 0 && line & (bridge | tunnel) == 0
    }

    static func of(layer: String, bridge: String, tunnel: String) -> Int32 {
        // Clamped, as `layer` is free text and might overflow.
        let deck = min(max(Int32(layer) ?? 0, -furthestLayer), furthestLayer)
        let isUnderground = tunnel != "no" && tunnel != buildingPassage
        return deck * perLayer + (bridge == "no" ? 0 : Self.bridge) + (isUnderground ? Self.tunnel : 0)
    }
}

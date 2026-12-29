enum GroundLayers {
    /// Under a wood: residential areas, villages, suburbs, the grounds of hotels and camps. OSM
    /// draws a wood across a settlement without a hole in either.
    static let tints = [0x10, 0x03, 0x02, 0x21]
    /// The floor of a wood and its 3 kinds.
    static let forest = [0x59, 0x50, 0x57, 0x58]
    /// Over the tints: the forest and the orchard.
    static let woods = forest + [0x4e]

    /// Under the tints: scrub and its floor, vineyards, allotments, fields, farms, grass, heath,
    /// plateaux, tundra, sand and ice.
    static let openCovers: Set<Int> = [
        0x4f, 0x5b, 0x1b, 0x5a, 0x1c, 0x26, 0x2a, 0x55, 0x1e, 0x1f, 0x52, 0x53, 0x4d
    ]
}

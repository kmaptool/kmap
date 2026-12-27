/// A node, a line or an area of the ground, for `KindCensus`.
struct GroundObject {
    /// By slot in `GroundIndex`.
    let slot: Int
    /// Its `GroundKind` by place in a list; that of nil where it is not to be counted.
    var kind: Int
    let extent: Double
    /// The places to look at. Empty where it is not to be counted.
    var telling: [UInt64]
    /// Whether the map has a place of it that is no other's.
    var isHeld = false
    /// Of what lies in a hole of another area, whether an area is drawn there; nil for the rest. Its
    /// places are the other's too.
    var isFilled: Bool?
    /// Whether it is a part of the edge of an area.
    var isPiece = false
}

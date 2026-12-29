import Foundation

struct PortedCode {
    let ours: Int
    let theirs: Int
    let kind: MapElementKind
    let meaning: String
    /// Their elements identified as this meaning, and as the others drawn with the same picture
    /// here.
    let witnesses: Int
    /// The line width where not the picture's own: drawn at every zoom it has the width of the
    /// far rung, and no road is wider than one above it.
    var width: Int?
    /// What settles a number 2 meanings share: ground covered for a fill, sightings otherwise.
    var weight: Double = 0
    var rivals: [PortRival] = []
}

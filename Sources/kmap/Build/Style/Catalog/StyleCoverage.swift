import Foundation

struct StyleCoverage {
    let kind: MapElementKind
    let both: Int
    /// Emitted and not drawn by the TYP, so the device draws its own. Not on purpose.
    let unstyled: [Int]
    /// Not drawn, and marked as on purpose.
    let deliberate: [Int]
    /// Drawn and never emitted.
    let unused: [Int]

    var emitted: Int { both + unstyled.count + deliberate.count }
    var styled: Int { both + unused.count }
}

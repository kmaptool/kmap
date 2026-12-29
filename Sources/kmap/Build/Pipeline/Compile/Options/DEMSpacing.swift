import Foundation

/// The spacings of the elevation points, for each level.
enum DEMSpacing {
    /// Of the coarse levels. The last one sets the farthest zoom with hillshading and matches
    /// `DEMOptions.overviewDistance`.
    private static let bands = [26496, 52992, 106048]
    private static let ofOneArcSecond = 3312.0, ofThreeArcSeconds = 9936.0
    /// mkgmap rounds a spacing to a multiple of this.
    private static let step = 16

    /// From the spacing of the source up to the first band, so the spacings only grow.
    static func list(for levels: LevelsProfile, oneArcSecond: Bool) -> String {
        let start = oneArcSecond ? ofOneArcSecond : ofThreeArcSeconds
        let head = max(0, levels.levelCount - bands.count), span = Double(bands[0]) / start
        let fine = (0..<head).map { at in
            Int((start * pow(span, Double(at) / Double(head)) / Double(step)).rounded()) * step
        }
        return (fine + bands.suffix(levels.levelCount - head)).map(String.init).joined(separator: ",")
    }
}

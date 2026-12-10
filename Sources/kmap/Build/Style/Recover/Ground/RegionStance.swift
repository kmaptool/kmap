import Foundation

/// A region and how its own ground stands to the map: its outline less what an earlier extract
/// holds.
struct RegionStance {
    /// The least drawn density, as a fraction of the map's average: sea and an overhung neighbour
    /// hold almost none.
    static let denseEnough = 0.2

    let region: Region
    /// Share of the region's own ground under the map's tiles.
    let inside: Double
    /// Share of the map's drawn data on the region's own ground.
    let share: Double
    /// Drawn density against the map's average: 1 is ordinary, near 0 is empty tiles over a
    /// neighbour.
    let density: Double
    /// In RGN bytes: an absolute measure, unlike `share`.
    let drawn: Double
    /// Share of the map's drawn data anywhere inside the region's outline.
    let whole: Double

    var isDrawnOn: Bool {
        share > 0 && density >= Self.denseEnough
    }

    /// Most of what it holds of the map lies on its own ground, so its own extract is the one to
    /// read.
    var standsAlone: Bool { share * 2 > whole }
}

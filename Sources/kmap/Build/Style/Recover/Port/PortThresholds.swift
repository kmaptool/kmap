import Foundation

enum PortThresholds {
    /// A rule with no band, in ladder units: further in than any zoom.
    static let everyZoom = 100

    /// Below this a picture is a coincidence.
    static let fewestToPort = 3

    /// What a rung must hold against the best-attested picture to be a zoom of the meaning, not a
    /// stray.
    static let rungShare = 0.1

    /// Most of the objects.
    static let most = 0.5

    /// How much of what their number drew must be this meaning for the picture to be its own:
    /// their forest lies inside 30 reserves, a fraction of a percent of it.
    static let strayShare = 0.02

    /// How often a picture below that share must still be seen: a garden drawn as a park, not 5
    /// fords under a marker.
    static let fewestIfStray = 50
}

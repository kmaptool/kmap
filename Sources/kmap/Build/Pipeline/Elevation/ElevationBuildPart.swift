import Foundation

enum ElevationBuildPart: Hashable, Sendable {
    case convert, water, trace, summits

    /// Seconds on Germany, per cell and per GB of extract.
    static let secondsPerCell = 0.2
    static let waterSecondsPerGB = 4.0
    static let summitSecondsPerGB = 0.8
}

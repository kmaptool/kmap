import Foundation

/// An end of a way, and the nearest line it stops short of.
struct RepairCandidate {
    let end: RoadEnd
    let line: NearestLine
}

import Foundation

/// The way a barrier is on. Of several the last one here counts: a gate in a fence and on a path is
/// on a path.
enum BarrierWayKind: Int, Comparable {
    case none = 0, fence, major, minor, path

    private static let paths: Set<String> = [
        "path", "footway", "track", "bridleway", "cycleway", "steps", "via_ferrata"
    ]
    private static let minors: Set<String> = ["service", "residential", "living_street", "unclassified", "pedestrian"]
    /// Round a plot. A gate in one of these is a private entrance.
    private static let fences: Set<String> = ["fence", "wall", "hedge", "retaining_wall", "city_wall", "guard_rail"]

    /// The value of the tag that the style reads.
    var word: String {
        switch self {
        case .none: "none"
        case .fence: "fence"
        case .major: "major"
        case .minor: "minor"
        case .path: "path"
        }
    }

    /// Nil for a way that does not count.
    static func of(highway: String?, barrier: String?) -> BarrierWayKind? {
        if let highway { return paths.contains(highway) ? .path : minors.contains(highway) ? .minor : .major }
        guard let barrier, fences.contains(barrier) else { return nil }
        return .fence
    }

    static func < (a: BarrierWayKind, b: BarrierWayKind) -> Bool { a.rawValue < b.rawValue }
}

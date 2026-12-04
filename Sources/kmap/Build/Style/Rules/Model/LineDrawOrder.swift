import Foundation

/// Which line covers which. A receiver paints lines in the order they are stored, and mkgmap
/// stores them as they arrive, so a river could cover a road. The patched mkgmap sorts by these
/// ranks: contours, other lines, roads by importance.
enum LineDrawOrder {
    /// By what the road carries. The larger is painted later, so on top.
    private static let rankByHighway: [String: Int] = [
        "path": 1, "footway": 1, "cycleway": 1, "steps": 1, "bridleway": 1, "track": 1,
        "service": 2, "residential": 2, "living_street": 2, "pedestrian": 2,
        "unclassified": 2, "road": 2, "busway": 2,
        "tertiary": 3, "tertiary_link": 3,
        "secondary": 4, "secondary_link": 4,
        "primary": 5, "primary_link": 5,
        "trunk": 6, "trunk_link": 6,
        "motorway": 7, "motorway_link": 7
    ]

    /// The rank of lines that are no road, where there are contours.
    private static let aboveContours = 1

    /// The highest, where several rules emit 1 code.
    static func ranks(in index: RuleSetIndex) -> [Int: Int] {
        var ranks: [Int: Int] = [:]
        for meaning in index.byKind[.line]?.values ?? [:].values {
            var best = 0
            for tag in meaning.tags {
                guard tag.hasPrefix("highway=") else { continue }
                best = max(best, rankByHighway[String(tag.dropFirst("highway=".count))] ?? 0)
            }
            if best > 0 { ranks[meaning.code] = best }
        }
        return ranks
    }

    /// Contours have no rank, so they stay at the bottom, and every other line moves 1 up.
    static func ranks(in index: RuleSetIndex, overContours contours: Set<Int>) -> [Int: Int] {
        let roads = ranks(in: index)
        var lifted: [Int: Int] = [:]
        for code in index.codes(.line) where !contours.contains(code) {
            lifted[code] = (roads[code] ?? 0) + aboveContours
        }
        return lifted
    }

    /// Nil where the style has no roads.
    /// - Parameter contours: empty for a map without them.
    static func option(in index: RuleSetIndex, overContours contours: Set<Int> = []) -> String? {
        guard !ranks(in: index).isEmpty else { return nil }
        let ranks =
            contours.isEmpty
            ? ranks(in: index)
            : ranks(in: index, overContours: contours)
        let list = ranks.sorted { $0.key < $1.key }
            .map { "\(TypeMeaning.hex($0.key)):\($0.value)" }
        return "--x-line-draw-order=" + list.joined(separator: ",")
    }
}

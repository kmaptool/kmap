import Foundation

struct CodeEvidence {
    var kind: ElementKind
    var type: Int
    /// By OSM id, so a way drawn on 5 levels counts once.
    var sources: [Int64: [String: String]] = [:]
    var elements = 0
    var unmatched = 0
    var ambiguous = 0
    /// Identified elements per resolution: a road set for the zoomed-out levels shows as a code
    /// living only at the coarse end.
    var resolutions: [Int: Int] = [:]
    /// The zoom each source was seen at: 1 code may draw 2 meanings, 1 meaning a different code
    /// per zoom.
    var sourceZoom: [Int64: Int16] = [:]
    /// The ground each area covers, in map units squared: a number shared by 2 meanings wears the
    /// one covering more.
    var extent: [Int64: Double] = [:]
}

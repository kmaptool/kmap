import Foundation

/// A meaning as the default rules see it, with the witnesses 1 code gave it.
struct MeaningBucket {
    var lines: [DefaultRuleLine]
    var tags: [String: Int] = [:]
    var resolutions: [Int: Int] = [:]
    var ids: Set<Int64> = []
    /// Witnesses tagged `building=*`.
    var built = 0

    var count: Int { ids.count }
    var isBuilt: Bool { built * 2 > count }
    /// The commonest tag.
    var name: String {
        tags.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? ""
    }

    /// Whether it is the look of the meaning at a zoom that another code does not draw it at.
    func isStroke(besides zooms: Set<Int>) -> Bool {
        resolutions.contains { !zooms.contains($0.key) && $0.value >= DeriveThresholds.fewestStroke }
    }
}

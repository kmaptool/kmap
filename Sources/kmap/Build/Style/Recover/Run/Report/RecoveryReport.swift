import Foundation

struct RecoveryReport {
    var frame = BBox.empty
    var extracts: [URL] = []
    var elements = 0
    var share = 0.0
    var drawn: DrawnGround?
    /// What the run left unsure and where the rest of the map draws it: set where more ground was
    /// asked about and the map was not read whole.
    var remainder: RecoveryRemainder?
    var outcomes: [String: CodeOutcome] = [:]
    var style = ""
    /// The code page of their TYP, which `style`'s labels are in.
    var codePage: Int?
    var uncovered: [PortedCode] = []
    var ported: [MapElementKind: Int] = [:]
    var contested: [PortedCode] = []
    /// The reassignment list, for the style editor and for a style kept on the map's own numbers.
    var sheet = ""
    /// Tag to code key to identified sources, for `recover-check`.
    var codesByTag: [String: [String: Int]] = [:]
    var areaByTag: [String: [String: Double]] = [:]
    /// How many objects of each meaning the ground holds, so a tag it never carries is no omission
    /// of the map.
    var groundTags: [String: Int] = [:]

    func settled(of left: RecoveryRemainder) -> Int {
        outcomes.values.filter {
            ($0.status == .resolved || $0.status == .noRule)
                && left.seen[Evidence.slot($0.kind, $0.type)] != nil
        }.count
    }
}

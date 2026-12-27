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
    var extentByTag: [String: [String: Double]] = [:]
    /// What drew the objects of a tag, by the numbers kmap's rules give them.
    var byNumbers: [String: [RuledNumbers: [String: Sighting]]] = [:]
    /// How many objects each code of theirs drew, by the rule of ours: its place in `ObjectNumbers`.
    var byRule: [MapElementKind: [Int: [Int: ZoomTally]]] = [:]
    /// The same by each rule before it that draws the object and goes on.
    var byPassedRule: [MapElementKind: [Int: [Int: ZoomTally]]] = [:]
    /// The same by the rule that makes the object a road.
    var byRoad: [Int: [Int: Int]] = [:]
    /// How much of the objects on the ground the map draws, by the same numbers.
    var ground: GroundCensus.Counts = [:]
    /// How many objects of each meaning the ground holds, so a tag that it lacks is no omission
    /// of the map.
    var groundTags: [String: Int] = [:]

    func settled(of left: RecoveryRemainder) -> Int {
        outcomes.values.filter {
            ($0.status == .resolved || $0.status == .noRule)
                && left.seen[Evidence.slot($0.kind, $0.type)] != nil
        }.count
    }
}

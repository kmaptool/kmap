/// Which tags that an object lacks may still be there when its rule is read.
struct AbsentTags {
    private static let ofWaysOnly: Set<String> = ["mkgmap:area2poi", "mkgmap:line2poi", "mkgmap:line2poitype"]

    /// The tags that the rules set.
    var made: Set<String> = []
    /// Whether the actions of the rules are carried out, so what they set is there.
    var areActionsRun = false
    /// Whether the object is a node: mkgmap marks the points that it makes of ways.
    var isNode = false

    func mayBeThere(_ key: String) -> Bool {
        // A function whose value is not known.
        if key.hasSuffix("()") { return true }
        if made.contains(key) { return !areActionsRun }
        if isNode, Self.ofWaysOnly.contains(key) { return false }
        return Self.isAdded(key)
    }

    /// Tags that OSM does not have: mkgmap and kmap add them to an object.
    static func isAdded(_ key: String) -> Bool { ["mkgmap:", "exit:", "kmap:"].contains { key.hasPrefix($0) } }
}

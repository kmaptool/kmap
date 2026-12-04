import Foundation

enum FerrataRules {
    /// Ungraded, 0 and A.
    static let plainCode = 0x37
    /// `via_ferrata_scale` 2 to 6, B to F in the Alps.
    static let grades: [(scale: String, code: Int)] = [
        ("2", 0x39), ("3", 0x3a), ("4", 0x3b), ("5", 0x3c), ("6", 0x3d)
    ]
    static let pathCode = 0x0e
    /// The road has a plain line, so it gets no twin. Always true: no way has the tag.
    static let ownTwin = "kmap:own_twin!=yes"
}

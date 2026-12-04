import Foundation

/// Shared by the pass that writes them and the overview pass, which finds them by their text.
struct ForestRules {
    static let wood = "(landuse=forest | landuse=wood | natural=wood)"

    let words: StyleWords

    private var kinds: [(tag: String, type: String, word: String)] {
        [
            ("needleleaved", "0x57", "forest.coniferous"), ("broadleaved", "0x58", "forest.broadleaved"),
            ("mixed", "0x50", "forest.mixed")
        ]
    }

    /// With the kind in brackets, or for a name.
    func lines(resolution: Int) -> [String] {
        kinds.flatMap { kind in
            let condition = "\(Self.wood) & leaf_type=\(kind.tag)", type = "[\(kind.type) resolution \(resolution)]"
            return [
                "\(condition) & name=* { name '${name} (\(words(kind.word + "-suffix")))' } \(type)",
                "\(condition) { name '\(words(kind.word))' } \(type)"
            ]
        }
    }
}

import Foundation

/// The TYP a build compiles, and what was done to it.
struct AugmentedTyp {
    /// The original, or its copy with the additions.
    let url: URL
    /// The added types, for the log.
    var added: [String] = []
    /// What was done with the day or night drawings, for the log.
    var theme: String?
    /// Why nothing could be added.
    var refusal: String?
    /// Marks of kmap moved off the numbers of the style: old code to new. The rules move too.
    var moved: [MapElementKind: [Int: Int]] = [:]
    /// Whether the woods were put over the ground tints.
    var woodsLaidOver = false
    /// The option of mkgmap for the open ground laid over the woods: `--x-shape-lift=`, each fill with
    /// its copy, then the woods.
    var shapeLift: String?
}

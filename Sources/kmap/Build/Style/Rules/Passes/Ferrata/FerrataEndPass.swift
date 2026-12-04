import Foundation

/// An icon at each end of a via ferrata, on the nodes the annotate pass marks.
struct FerrataEndPass: RulePass {
    static let code = 0x660a
    /// Whatever the number and the resolution.
    static let head = "kmap:ferrata_end=yes ["

    /// First and going on, so a node that is also something else keeps its own icon.
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: via ferrata ends"
        let rule = "\(Self.head)\(TypeMeaning.hex(Self.code)) resolution 22 continue]"
        guard
            try files.prepend(
                "\(marker) ---------------------------------------------\n\(rule)",
                marked: marker,
                to: "points"
            )
        else { return }
        log.append("via ferrata ends marked")
    }
}

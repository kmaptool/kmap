import Foundation

/// A plain floor under scrub, as the texture waits for the zoom of the paths.
struct ScrubFloorPass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: scrub floor"
        let rules = [
            marker + " ------------------------------------------------",
            "# The texture follows on its own number.",
            "natural=scrub [0x5b resolution 18 continue]"
        ]
        switch try files.insert(
            rules.joined(separator: "\n"),
            marked: marker,
            beforeLineWith: "natural=scrub [0x4f",
            into: "polygons"
        ) {
        case .added: log.append("scrub given a plain floor, as the woods have")
        case .missingAnchor: log.warn("the stock scrub rule was not found - scrub left without a floor")
        case .leftAlone: break
        }
    }
}

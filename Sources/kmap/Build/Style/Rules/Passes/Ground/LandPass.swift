import Foundation

/// Land under everything, so a receiver never shows its own background. mkgmap makes it with
/// `--generate-sea` and drops it without a rule.
struct LandPass: RulePass {
    /// mkgmap refuses 0x4a in a rule.
    static let type = "0x27"

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: land under everything"
        let rules = """
            \(marker) --------------------------------------------
            # 17 is on every level of a tile. In the TYP the background 0x4b needs a draw level of
            # its own below this type, or a fenix draws the map black.
            natural=land [\(Self.type) resolution 17]
            """
        guard try files.insertBeforeFinalize(rules, marked: marker, into: "polygons")
        else { return }
        log.append("land drawn under everything, so the device background never shows")
    }
}

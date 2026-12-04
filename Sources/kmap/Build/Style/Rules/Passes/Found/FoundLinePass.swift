import Foundation

struct FoundLinePass: RulePass {
    static let marker = "# --- kmap: drawn nowhere until now (lines)"

    static let rules = """
        \(marker) -------------------------

        # 0x17 is the fence and the breakwater. Not routable, and neither is an abandoned
        # railway.
        natural=tree_row [0x17 resolution 24]
        man_made=groyne [0x17 resolution 23]
        man_made=dyke [0x17 resolution 23]
        railway=abandoned | railway=razed | railway=dismantled [0x17 resolution 23]
        """

    static let waterwayMarker = "# --- kmap: drawn nowhere until now (waterways)"

    /// The stock rule for any other water would draw a stream that runs dry.
    static let waterwayRules = """
        \(waterwayMarker) ---------------------
        # 0x18 is the stream, 0x26 one that runs dry.
        waterway=ditch & intermittent=yes [0x26 resolution 23]
        waterway=ditch [0x18 resolution 23]
        # 0x17 is the fence and the wall.
        waterway=dam [0x17 resolution 22]
        waterway=weir [0x17 resolution 23]
        """

    func apply(to files: RuleFiles, log: Log) throws {
        let lines = try files.insertBeforeFinalize(
            Self.rules,
            marked: Self.marker,
            into: "lines"
        )
        let waterways = try files.insert(
            Self.waterwayRules,
            marked: Self.waterwayMarker,
            aheadOfEvery: "waterway",
            into: "lines"
        )
        guard lines || waterways else { return }
        log.append("ditches, tree rows, dams and abandoned railways added to the rule set")
    }
}

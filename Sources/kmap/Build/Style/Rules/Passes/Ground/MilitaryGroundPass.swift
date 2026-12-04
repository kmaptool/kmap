import Foundation

/// Closed military ground from the zoom of the protected areas, with an edge of its own.
struct MilitaryGroundPass: RulePass {
    static let edgeRules = """
        # --- kmap: military edge ---------------------------------------------

        # `continue` and the mark as for the protected areas.

        landuse=military {set kmap:mil_edge=yes} [0x2d resolution 18 continue with_actions]
        military=danger_area & kmap:mil_edge!=* {set kmap:mil_edge=yes} [0x2d resolution 18 continue with_actions]
        military=range & kmap:mil_edge!=* {set kmap:mil_edge=yes} [0x2d resolution 18 continue with_actions]
        military=airfield & kmap:mil_edge!=* {set kmap:mil_edge=yes} [0x2d resolution 20 continue with_actions]
        military=base & kmap:mil_edge!=* {set kmap:mil_edge=yes} [0x2d resolution 20 continue with_actions]
        military=barracks & kmap:mil_edge!=* {set kmap:mil_edge=yes} [0x2d resolution 23 continue with_actions]
        """

    /// Drawn at 19 and 20 in the stock style.
    private static let zones = [
        "landuse=military [0x04 resolution 19]", "military=danger_area [0x11 resolution 20]",
        "military=range [0x04 resolution 20]"
    ]

    func apply(to files: RuleFiles, log: Log) throws {
        _ = try files.replace(Self.zones.map { ($0, $0.dropLast(3) + "18]") }, in: "polygons")
        try files.insertBeforeFinalize(Self.edgeRules, marked: "# --- kmap: military edge", into: "lines")
    }
}

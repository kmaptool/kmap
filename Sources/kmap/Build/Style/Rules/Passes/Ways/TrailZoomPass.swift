import Foundation

/// Paths, tracks and landmark lines from resolution 22. Whole rules, so a changed mkgmap is
/// noticed.
struct TrailZoomPass: RulePass {
    private static let rules = [
        "highway=path [0x0e road_class=0 road_speed=0 resolution 23]  # kmap: not the footway's number",
        "highway=track [0x0a road_class=0 road_speed=1 resolution 22]",
        "highway=unsurfaced [0x0a road_class=0 road_speed=1 resolution 22]",
        "highway=bridleway [0x07 road_class=0 road_speed=0 resolution 23]",
        "highway=cycleway [0x11 road_class=0 road_speed=1 resolution 23]",
        "highway=via_ferrata [0x37 resolution 22]",
        "natural=cliff {name '${name}'} [0x2b resolution 22 continue]",
        "man_made=cutline [0x23 resolution 21]",
        "(kmap:fell_edge=yes | (natural=fell & name=*)) & highway!=* {name '${name}'} "
            + "[0x12 resolution 21 continue with_actions]"
    ]

    func apply(to files: RuleFiles, log: Log) throws {
        guard var text = files.text("lines") else { return }
        var touched = 0
        for rule in Self.rules {
            guard text.contains(rule) else {
                log.warn("rule not found, left at its own zoom — \(rule.prefix(28))")
                continue
            }
            let earlier = rule.replacingOccurrences(
                of: "resolution [0-9]+",
                with: "resolution 22",
                options: .regularExpression
            )
            text = text.replacingOccurrences(of: rule, with: earlier)
            touched += 1
        }
        guard touched > 0 else { return }
        try files.write(text, to: "lines")
        log.append("\(touched) trail rule(s) drawn from resolution 22")
    }
}

import Foundation

/// Points other maps draw and the stock style does not, on numbers in use for their kind. 1 tag to
/// a line, as the hide catalogue takes 1 entry per rule.
struct FoundPointPass: RulePass {
    static let marker = "# --- kmap: drawn nowhere until now (points)"

    static let rules = """
        \(marker) ------------------------
        # On numbers the style uses, so any TYP has a picture for them.

        # 0x6411 is the pylon.
        power=tower [0x6411 resolution 24]
        power=generator [0x6411 resolution 24]
        man_made=water_tower [0x6411 resolution 24]
        man_made=survey_point [0x6411 resolution 24]
        # A number of its own in the palettes.
        man_made=lighthouse [0x6415 resolution 24]
        man_made=beacon [0x6411 resolution 24]
        highway=milestone [0x6411 resolution 24]

        # 0x0b00 is the hamlet; these are names alone.
        place=locality & name=* [0x0b00 resolution 24]
        place=isolated_dwelling & name=* [0x0b00 resolution 24]

        # 0x3003 is the town hall.
        office=government [0x3003 resolution 24]

        # 0x2f09 is the marina and the ferry pier.
        leisure=slipway [0x2f09 resolution 24]

        # 0x2c08 is the sports pitch, 0x2c02 the ruins.
        leisure=fishing [0x2c08 resolution 24]
        military=bunker [0x2c02 resolution 24]
        """

    func apply(to files: RuleFiles, log: Log) throws {
        guard
            try files.insertBeforeFinalize(
                Self.rules,
                marked: Self.marker,
                into: "points"
            )
        else { return }
        log.append("pylons, trig points and eight other point kinds added to the rule set")
    }
}

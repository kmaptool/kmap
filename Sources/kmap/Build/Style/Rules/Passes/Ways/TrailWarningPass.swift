import Foundation

/// Via ferrata, SAC grade from T3 up, visibility and fords, on the way itself.
struct TrailWarningPass: RulePass {
    private static let grades = [
        ("demanding_mountain_hiking", "T3"), ("alpine_hiking", "T4"),
        ("demanding_alpine_hiking", "T5"), ("difficult_alpine_hiking", "T6")
    ]

    private static let lost = "(trail_visibility=no | trail_visibility=horrible)"

    private static let faint = "trail_visibility=bad"

    private static let ferrata = "(highway=via_ferrata | sport=via_ferrata | via_ferrata_scale=*)"

    /// A to F for 1 to 6; a `+` or `-` stays.
    private static let letter =
        "${via_ferrata_scale|subst:1=>A|subst:2=>B|subst:3=>C|subst:4=>D|subst:5=>E|subst:6=>F}"

    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: trail warnings"

        let lost = words("trail.lost")
        let faint = words("trail.faint")
        let ferrata = words("trail.ferrata")
        let grade = words("trail.ferrata-grade")
        let gear = words("trail.ferrata-gear")
        let fordPlain = words("trail.ford")
        let fordStones = words("trail.ford-stones")

        func pair(_ condition: String, _ suffix: String) -> String {
            "\(condition) & name=* { name '${name} (\(suffix))' }\n"
                + "\(condition) & name!=* { name '\(suffix)' }"
        }

        // The first match names the way, so a grade with its visibility goes above each alone.
        let visibility = [(Self.lost, lost), (Self.faint, faint)]
        var graded: [String] = []
        for (scale, grade) in Self.grades {
            let sac = "\(words("trail.\(grade.lowercased())")) \(grade)"
            for (seen, word) in visibility {
                graded.append(pair("sac_scale=\(scale) & \(seen)", "\(sac), \(word)"))
            }
            graded.append(pair("sac_scale=\(scale)", sac))
        }

        let rules = """
            \(marker) ---------------------------------------------
            # First and without a type, so the rules below still draw the way.

            # A via ferrata says so before its sac_scale or visibility does.
            \(pair("\(Self.ferrata) & via_ferrata_scale=* & via_ferrata_scale!=0", "\(grade) \(Self.letter), \(gear)"))
            \(pair("\(Self.ferrata) & (via_ferrata_scale!=* | via_ferrata_scale=0)", ferrata))
            \(graded.joined(separator: "\n"))
            \(pair(Self.lost, lost))
            \(pair(Self.faint, faint))

            # A ford on the way, which the point rules do not see.
            \(pair("ford=stepping_stones", fordStones))
            \(pair("(ford=yes | ford=stream)", fordPlain))
            """

        // A typed rule ends the way, and the stock style deletes `highway=via_ferrata`.
        guard try files.prepend(rules, marked: marker, to: "lines")
        else { return }
        log.append("trail visibility, difficulty and via ferrata warnings added")
    }
}

import Foundation

/// A via ferrata routed as a path and drawn by its grade, with 2 rules for each: a road on the
/// number of the path, then a plain line, which is seen and picked by the cursor.
struct FerrataGradePass: RulePass {
    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: via ferrata grades"
        let head = "highway=via_ferrata [\(TypeMeaning.hex(FerrataRules.plainCode)) "
        let added = try files.amend("lines", unlessMarked: marker) { text in
            var lines = text.components(separatedBy: "\n")
            guard let at = lines.firstIndex(where: { $0.hasPrefix(head) }) else { return false }
            let zoom = lines[at].dropFirst(head.count).prefix { $0 != "]" }
            var rules = [marker]
            for grade in FerrataRules.grades {
                let condition = "highway=via_ferrata & via_ferrata_scale ~ '\(grade.scale)[+-]?'"
                rules.append(Self.road(condition, zoom: zoom))
                rules.append("\(condition) [\(TypeMeaning.hex(grade.code)) \(zoom)]")
            }
            rules.append(Self.road("highway=via_ferrata", zoom: zoom))
            lines.insert(contentsOf: rules, at: at)
            text = lines.joined(separator: "\n")
            return true
        }
        if added { log.append("via ferrata routed as a path and drawn by grade") }
    }

    /// On foot alone, whatever access OSM gives it, and unpaved.
    private static func road(_ condition: String, zoom: Substring) -> String {
        "\(condition) & \(FerrataRules.ownTwin) {add foot=yes; add access=no; set vehicle=no; set bicycle=no;"
            + " set motor_vehicle=no; set mkgmap:unpaved=1}"
            + " [\(TypeMeaning.hex(FerrataRules.pathCode)) road_class=0 road_speed=0 \(zoom) continue]"
    }
}

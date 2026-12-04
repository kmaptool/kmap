import Foundation

/// Draws a via ferrata as a path where the TYP has no picture for its line.
struct FerrataAsPath {
    var painted: Set<Int> = []
    /// A road without a twin keeps its picture, which would show under the line.
    var twinned: Set<Int> = []

    func apply(to files: RuleFiles) throws {
        let ours = Set([FerrataRules.plainCode] + FerrataRules.grades.map(\.code)).subtracting(painted)
        try files.amend("lines") { text in
            var out: [String] = []
            var changed = false
            for line in text.components(separatedBy: "\n") {
                guard line.hasPrefix("highway=via_ferrata"), !line.contains(RuleReassignment.mark),
                    let code = RuleText.code(of: line), ours.contains(code),
                    let road = out.last, road.contains(FerrataRules.ownTwin),
                    !(RuleText.code(of: road).map(twinned.contains) ?? false)
                else {
                    out.append(line)
                    continue
                }
                out[out.count - 1] = road.replacingOccurrences(of: " & " + FerrataRules.ownTwin, with: "")
                    .replacingOccurrences(of: " continue]", with: "]")
                changed = true
            }
            if changed { text = out.joined(separator: "\n") }
            return changed
        }
    }
}

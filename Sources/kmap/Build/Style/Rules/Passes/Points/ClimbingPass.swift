import Foundation

/// The climber icon. Ahead of the sports centre, which would draw a gym.
struct ClimbingPass: RulePass {
    static let code = 0x2c0e

    private static let marker = "# kmap: the climber badge, ahead of the sports centre"

    let words: StyleWords

    func apply(to files: RuleFiles, log: Log) throws {
        let edits = [22, 24].map { resolution in
            let centre =
                "leisure=sports_center | leisure=sports_centre {name '${name} (${sport})' | '${sport}'}"
                + " [0x2d0a resolution \(resolution)]"
            return (centre, rules(resolution: resolution) + "\n" + centre)
        }
        let added = try files.amend("points", unlessMarked: Self.marker) { RuleText.replace(edits, in: &$0) > 0 }
        guard added else { return }
        log.append("the climber badge on crags, routes and climbing gyms")
    }

    private func rules(resolution: Int) -> String {
        func pair(_ condition: String, _ word: String, at resolution: Int) -> [String] {
            let type = "[\(TypeMeaning.hex(Self.code)) resolution \(resolution)]"
            return [
                "\(condition) & name!=* { name '\(words(word))' } \(type)", "\(condition) { name '${name}' } \(type)"
            ]
        }
        let gym = pair("sport=climbing & leisure=sports_centre", "climbing.gym", at: resolution)[0]
        let spots =
            pair("sport=climbing", "climbing.climbing", at: resolution)
            + pair("climbing=crag", "climbing.crags", at: resolution)
            + pair("(climbing=area | climbing=boulder | climbing=yes)", "climbing.climbing", at: resolution)
            + pair("(climbing=route | climbing=route_bottom)", "climbing.route", at: 24)
        return ([Self.marker, gym] + spots)
            .joined(separator: "\n")
    }
}

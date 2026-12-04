import Foundation

extension StylePort {
    typealias TheirRung = (code: Int, count: Int, finest: Int, area: Double)

    static func ourNumbers(in rules: RuleSetIndex) -> [MapElementKind: [String: Set<Int>]] {
        var out: [MapElementKind: [String: Set<Int>]] = [:]
        for kind in MapElementKind.allCases {
            for meaning in rules.byKind[kind]?.values ?? [:].values {
                // The evidence keeps claimed buildings apart from what claims them.
                if kind == .polygon, meaning.code == ClaimedBuildingPass.code {
                    out[kind, default: [:]][claimedBuilding, default: []].insert(meaning.code)
                    continue
                }
                // The road of a via ferrata is no meaning of the path.
                let own = meaning.rules.filter { !$0.condition.contains(FerrataRules.ownTwin) }
                let tags =
                    own.count == meaning.rules.count
                    ? meaning.tags : ConditionTags.distilled(from: own.map(\.condition))
                for tag in tags {
                    out[kind, default: [:]][tag, default: []].insert(meaning.code)
                }
            }
        }
        return out
    }

    /// The numbers with a rule for the tag alone. A stream is 0x18; one that runs dry has a number
    /// only with `intermittent=yes`.
    static func plainHomes(in rules: RuleSetIndex) -> [MapElementKind: [String: Set<Int>]] {
        var out: [MapElementKind: [String: Set<Int>]] = [:]
        for kind in MapElementKind.allCases {
            for meaning in rules.byKind[kind]?.values ?? [:].values {
                if kind == .polygon, meaning.code == ClaimedBuildingPass.code { continue }
                for rule in meaning.rules where !rule.tail.contains("continue") {
                    for tag in ConditionTags.plain(of: rule.condition) {
                        out[kind, default: [:]][tag, default: []].insert(meaning.code)
                    }
                }
            }
        }
        return out
    }

    /// `resolution 22-23` reaches 23; `resolution 22` is drawn at every zoom from there in.
    static func rung(of tail: String) -> (banded: Bool, finest: Int) {
        guard
            let found = tail.range(
                of: "resolution [0-9]+(-[0-9]+)?",
                options: .regularExpression
            )
        else { return (false, GarminGrid.fullResolution) }
        let numbers = tail[found].split(separator: " ")[1].split(separator: "-")
        guard numbers.count == 2, let high = Int(numbers[1])
        else { return (false, GarminGrid.fullResolution) }
        return (true, high)
    }
}

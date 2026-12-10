import Foundation

/// What kmap's rules draw each meaning with, and how close in.
enum OurNumbers {
    static func byMeaning(in rules: RuleSetIndex) -> [MapElementKind: [String: Set<Int>]] {
        var out: [MapElementKind: [String: Set<Int>]] = [:]
        for kind in MapElementKind.allCases {
            for meaning in rules.byKind[kind]?.values ?? [:].values {
                // The evidence keeps claimed buildings apart from what claims them.
                if kind == .polygon, meaning.code == ClaimedBuildingPass.code {
                    out[kind, default: [:]][StylePort.claimedBuilding, default: []].insert(meaning.code)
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

    /// The numbers with a rule for the tag alone: a stream is 0x18; a dry one has a number only
    /// with `intermittent=yes`.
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

    /// `resolution 22-23` reaches 23; `resolution 22` draws at every zoom from there in.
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

    static func reach(in rules: RuleSetIndex) -> [MapElementKind: [Int: Int]] {
        var ourFinest: [MapElementKind: [Int: Int]] = [:]
        for kind in MapElementKind.allCases {
            for meaning in rules.byKind[kind]?.values ?? [:].values {
                // A rule with no band is the closest picture: bandless first, then by how close
                // the band is.
                let reach = meaning.rules.map { rung(of: $0.tail) }
                    .min { ($0.banded ? 1 : 0, -$0.finest) < ($1.banded ? 1 : 0, -$1.finest) }
                let held = ourFinest[kind]?[meaning.code] ?? 0
                // The furthest reach wins: 1 code may be emitted by several meanings.
                ourFinest[kind, default: [:]][meaning.code] =
                    max(
                        held,
                        (reach?.banded == false)
                            ? PortThresholds.everyZoom
                            : (reach?.finest ?? GarminGrid.fullResolution)
                    )
            }
        }
        return ourFinest
    }
}

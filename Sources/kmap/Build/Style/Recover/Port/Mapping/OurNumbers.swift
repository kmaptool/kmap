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
    static func reach(of tail: String) -> ZoomReach {
        guard let found = tail.firstMatch(of: #/resolution ([0-9]+)(?:-([0-9]+))?/#), let low = Int(found.output.1)
        else { return ZoomReach(finest: PortThresholds.everyZoom, coarsest: GarminGrid.fullResolution) }
        return ZoomReach(finest: found.output.2.flatMap { Int($0) } ?? PortThresholds.everyZoom, coarsest: low)
    }

    /// The numbers that every rule of theirs draws at the closest zoom.
    static func close(in rules: RuleSetIndex) -> [MapElementKind: Set<Int>] {
        rules.byKind.mapValues { meanings in
            Set(
                meanings.filter { $0.value.rules.allSatisfy { reach(of: $0.tail).finest >= GarminGrid.fullResolution } }
                    .keys
            )
        }
    }

    /// Of all the rules of a number.
    static func reach(in rules: RuleSetIndex) -> [MapElementKind: [Int: ZoomReach]] {
        rules.byKind.mapValues { meanings in
            meanings.compactMapValues { meaning in
                let reaches = meaning.rules.map { reach(of: $0.tail) }
                guard let finest = reaches.map(\.finest).max(), let coarsest = reaches.map(\.coarsest).min() else {
                    return nil
                }
                return ZoomReach(finest: finest, coarsest: coarsest)
            }
        }
    }
}

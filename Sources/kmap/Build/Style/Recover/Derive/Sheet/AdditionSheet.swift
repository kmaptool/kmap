import Foundation

/// Rules that did not exist, written above each file's first rule so they are reached
/// before the general ones.
struct AdditionSheet {
    let claims: RuleClaims
    /// The rules spoken for, which an addition is not anchored on.
    let claimed: [String: ClaimedRule]
    let rules: DefaultRuleBook

    /// 3 or more members of 1 key on 1 code become 1 family rule, only for a key this kind has no
    /// rules under: a wildcard above the file would shadow every dedicated rule.
    static func families(
        of ordered: [RuleAddition],
        kind: ElementKind,
        rules: DefaultRuleBook
    ) -> [RuleAddition] {
        var collapsed: [RuleAddition] = []
        var taken = Set<String>()
        for addition in ordered {
            let familyKey = addition.key + "@" + String(addition.type)
            let members = ordered.filter {
                $0.key + "@" + String($0.type) == familyKey
            }
            if members.count >= DeriveThresholds.fewestFamily,
                !rules.hasRules(key: addition.key, kind: kind)
            {
                if taken.insert(familyKey).inserted {
                    collapsed.append(
                        RuleAddition(
                            tag: addition.key + "=*",
                            key: addition.key,
                            type: addition.type,
                            witnesses: members.reduce(0) { $0 + $1.witnesses },
                            ids: members.reduce(into: Set<Int64>()) {
                                $0.formUnion($1.ids)
                            },
                            resolutions: members.reduce(into: [Int: Int]()) {
                                $0.merge($1.resolutions, uniquingKeysWith: +)
                            },
                            openOnly: members.filter(\.openOnly).count * 2 > members.count
                        )
                    )
                }
            } else {
                collapsed.append(addition)
            }
        }
        return collapsed
    }

    /// All of a file's additions go in 1 substitution, because they share an anchor.
    func lines() -> [String] {
        var sheet: [String] = []
        for (kind, wanted) in claims.additions.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            sheet.append(contentsOf: lines(kind, wanted))
        }
        return sheet
    }

    private func lines(_ kind: ElementKind, _ wanted: [RuleAddition]) -> [String] {
        let file = DefaultRuleBook.file(for: kind)
        guard
            let anchor = rules.firstRuleLine(
                in: file,
                avoiding: Set(claimed.values.flatMap { $0.lines.map(\.text) })
            )
        else { return [] }
        var sheet = ["@@ \(file)", "- \(anchor)"]
        // Busiest first, ties by tag then type, so every run writes the same sheet. 2 additions
        // for 1 tag over the same elements are layers; over others the busier takes the tag.
        let ordered = Self.families(
            of: wanted.sorted(by: {
                ($0.witnesses, $1.tag, $1.type) > ($1.witnesses, $0.tag, $0.type)
            }),
            kind: kind,
            rules: rules
        )
        // A source counts at its coarsest zoom: the addition seen finest for its tag draws to the
        // finest zoom.
        var topOfTag: [String: Int] = [:]
        for addition in ordered {
            guard let top = DeriveThresholds.steadyZooms(addition.resolutions).keys.max() else { continue }
            topOfTag[addition.tag] = max(topOfTag[addition.tag] ?? top, top)
        }
        for (index, addition) in ordered.enumerated() {
            guard let tag = RuleCondition.quoted(addition.tag) else { continue }
            let layered = ordered[(index + 1)...].contains {
                $0.tag == addition.tag && DeriveThresholds.paintsTheSame($0.ids, addition.ids)
            }
            sheet.append(
                contentsOf: additionLines(
                    addition,
                    condition: tag,
                    kind: kind,
                    layered: layered,
                    top: topOfTag[addition.tag]
                )
            )
        }
        sheet.append("+ \(anchor)")
        return sheet
    }

    private func additionLines(
        _ addition: RuleAddition,
        condition tag: String,
        kind: ElementKind,
        layered: Bool,
        top: Int?
    ) -> [String] {
        var lines: [String] = []
        let resolution = rules.typicalResolution(forKey: addition.key, kind: kind)
        // A line rule matching a closed way takes it from the polygons file, so the fill is never
        // drawn. Where our rules draw the key as an area too, the line continues.
        let overAnArea =
            kind == .line
            && rules.hasRules(
                key: addition.key,
                kind: .area
            )
        lines.append(
            "# their style draws \(addition.tag), ours had no rule"
                + " — \(addition.witnesses) of them identified"
        )
        // A bare resolution would also draw at every finer zoom, over another stroke's zooms.
        let band: String
        let zooms = DeriveThresholds.steadyZooms(addition.resolutions)
        if let low = zooms.keys.min(), let high = zooms.keys.max() {
            band = "\(low)-\(high == top ? GarminGrid.fullResolution : high)"
        } else {
            band = "\(resolution)"
        }
        let condition =
            tag
            + (addition.openOnly ? " & " + RuleCondition.openGroundOnly : "")
        lines.append(
            String(
                format: "+ %@ [0x%02x resolution %@%@]",
                condition,
                addition.type,
                band,
                layered || overAnArea ? " continue" : ""
            )
        )
        return lines
    }
}

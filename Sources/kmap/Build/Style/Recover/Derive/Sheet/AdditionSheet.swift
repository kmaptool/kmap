import Foundation

/// Rules that did not exist, written above each file's first rule so they are reached
/// before the general ones.
struct AdditionSheet {
    private static let houseNumber = "addr:housenumber"

    let claims: RuleClaims
    /// The claimed rules, which an addition is not anchored on.
    let claimed: [String: ClaimedRule]
    var areaPoints = AreaPoints()
    var numbers = NumberLevels()
    var exceptions: AdditionExceptions?
    /// What each code of theirs was seen drawing.
    var readings: [String: CodeReading] = [:]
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
        for kind in ElementKind.allCases.sorted(by: { $0.rawValue < $1.rawValue }) {
            let wanted = claims.additions[kind] ?? [], hidden = kind == .point ? withoutPoints() : []
            guard !wanted.isEmpty || !hidden.isEmpty else { continue }
            sheet.append(contentsOf: lines(kind, wanted, hidden))
        }
        return sheet + withPoints()
    }

    /// The rule of ours that ends the points of all but venues, without these areas.
    private func withPoints() -> [String] {
        let tags = areaPoints.present(pictures: claims.ruledPictures).compactMap { tag, pointed in
            RuleCondition.quoted(tag).map { tag in
                switch pointed {
                case .all, .none: return tag
                case .having(let key): return "\(tag) & \(key)=*"
                case .lacking(let key): return "\(tag) & \(key)!=*"
                }
            }
        }
        guard !tags.isEmpty else { return [] }
        let (mark, rule) = ("kmap:area_point", AreaPOIPass.others)
        return [
            "# the source map has points for these areas too", "@@ \(DefaultRuleBook.file(for: .point))", "- \(rule)",
            "+ mkgmap:area2poi=true & (\(tags.joined(separator: " | "))) { set \(mark)=yes }",
            "+ \(mark)!=yes & \(rule)"
        ]
    }

    /// The rule that ends the points of such areas.
    private func withoutPoints() -> [String] {
        let tags = areaPoints.absent(pictures: claims.pictures).compactMap { tag, pointed in
            RuleCondition.quoted(tag).map { tag in
                switch pointed {
                case .all, .none: return tag
                case .having(let key): return "\(tag) & \(key)!=*"
                case .lacking(let key): return "\(tag) & \(key)=*"
                }
            }
        }
        guard !tags.isEmpty else { return [] }
        let rule = "mkgmap:area2poi=true & (\(tags.joined(separator: " | "))) [0x2c00 resolution 24]"
        return ["# the source map has no points for these areas"] + SheetRuleText.nowhere([rule]).map { "+ " + $0 }
    }

    private func lines(_ kind: ElementKind, _ wanted: [RuleAddition], _ hidden: [String]) -> [String] {
        let file = DefaultRuleBook.file(for: kind)
        guard
            let anchor = rules.firstRuleLine(
                in: file,
                avoiding: Set(claimed.values.flatMap { $0.lines.map(\.text) })
            )
        else { return [] }
        var sheet = ["@@ \(file)", "- \(anchor)"] + hidden
        // Busiest first, ties by tag then type, so every run writes the same sheet. 2 additions
        // for 1 tag over the same elements are layers; over others the busier takes the tag.
        let ordered = Self.families(
            of: wanted.sorted(by: {
                ($0.witnesses, $1.tag, $1.type) > ($1.witnesses, $0.tag, $0.type)
            }),
            kind: kind,
            rules: rules
        )
        let bands = ordered.map { band(of: $0, kind) }
        let without = exceptions?.kinds(for: ordered, at: bands, kind)
        for (index, addition) in ordered.enumerated() {
            guard let tag = RuleCondition.quoted(addition.tag) else { continue }
            let layered = ordered[(index + 1)...].contains {
                $0.tag == addition.tag && DeriveThresholds.paintsTheSame($0.ids, addition.ids)
            }
            sheet.append(
                contentsOf: additionLines(
                    addition,
                    condition: tag,
                    without: without?[index] ?? [],
                    kind: kind,
                    band: bands[index],
                    layered: layered
                )
            )
        }
        sheet.append("+ \(anchor)")
        return sheet
    }

    /// The rule stands above those that end the points of areas. The point of areas with a house number
    /// alone is that number.
    private func pointCondition(of addition: RuleAddition) -> String {
        let (nodes, areas) = ("mkgmap:area2poi!=true", "kmap:dup_venue!=yes")
        switch areaPoints.pointed(addition.tag, by: addition.type) {
        case .having(Self.houseNumber):
            return "(\(nodes) | \(Self.houseNumber)=*) & \(areas) { name '${\(Self.houseNumber)}' }"
        case .all: return areas
        case .none: return nodes
        case .having(let key): return "(\(nodes) | \(key)=*) & \(areas)"
        case .lacking(let key): return "(\(nodes) | \(key)!=*) & \(areas)"
        }
    }

    /// Nodes told of the kinds: areas with a point of the number keep it. Where all of the tag have one,
    /// those that are of such a kind too are told by themselves.
    private func leaving(_ kinds: [String], by addition: RuleAddition, _ kind: ElementKind) -> [String] {
        let without: ([String]) -> [String] = { $0.compactMap(RuleCondition.without) }
        let pointed = kind == .point ? areaPoints.pointed(addition.tag, by: addition.type) : .none
        guard pointed != .none else { return without(kinds) }
        let bare = kinds.filter {
            pointed == .all && areaPoints.isAbsent(addition.type, from: $0, having: addition.key)
        }
        let nodes = without(kinds.filter { !bare.contains($0) })
        return without(bare)
            + (nodes.isEmpty ? [] : ["(mkgmap:area2poi=true | \(nodes.joined(separator: " & ")))"])
    }

    /// Whether the number draws little else, so that it is drawn where the number is.
    private func isMost(of kind: ElementKind, _ addition: RuleAddition) -> Bool {
        guard let read = readings[DeriveKeys.code(kind, addition.type)] else { return false }
        return Double(addition.witnesses) >= DeriveThresholds.purity * Double(read.meant)
    }

    /// The zooms where it was seen, or those usual for the key. A bare resolution would also draw at every
    /// finer zoom, over another stroke's zooms.
    private func band(of addition: RuleAddition, _ kind: ElementKind) -> ZoomBand {
        let zooms = DeriveThresholds.steadyZooms(addition.resolutions)
        guard let low = zooms.keys.min(), let high = zooms.keys.max() else {
            let usual = rules.typicalResolution(forKey: addition.key, kind: kind)
            return ZoomBand(low: usual, high: GarminGrid.fullResolution)
        }
        let seen = ZoomBand(low: low, high: high)
        return isMost(of: kind, addition) ? numbers.widened(seen, kind, addition.type) : seen
    }

    private func additionLines(
        _ addition: RuleAddition,
        condition tag: String,
        without kinds: [String],
        kind: ElementKind,
        band: ZoomBand,
        layered: Bool
    ) -> [String] {
        var lines: [String] = []
        // A line rule matching a closed way takes it from the polygons file, so the fill is never
        // drawn. Where our rules draw the key as an area too, the line continues.
        let overAnArea =
            kind == .line
            && rules.hasRules(
                key: addition.key,
                kind: .area
            )
        // The rules below give such areas the points of their other tags.
        let isBesideOthers =
            kind == .point
            && areaPoints.isBesideOthers(addition.type, key: addition.key, pictures: claims.pictures)
        lines.append(
            "# their style draws \(addition.tag), ours had no rule"
                + " — \(addition.witnesses) of them identified"
        )
        let condition =
            ([tag] + leaving(kinds, by: addition, kind)).joined(separator: " & ")
            + (addition.openOnly ? " & " + RuleCondition.openGroundOnly : "")
            + (kind == .point ? " & " + pointCondition(of: addition) : "")
        lines.append(
            String(
                format: "+ %@ [0x%02x %@%@]",
                condition,
                addition.type,
                addition.resolutions.isEmpty ? "resolution \(band.low)" : band.text,
                layered || overAnArea || isBesideOthers ? " continue" : ""
            )
        )
        return lines
    }
}

import Foundation

extension StylePort {
    /// Our numbers for what their map leaves to the receiver, as a town. Declared in the ported
    /// TYP, or the build would silence the rule.
    static func leftToTheDevice(
        codesByTag: [String: [String: Int]],
        rules: RuleSetIndex,
        theirTyp: TypSource,
        ported: [Ported]
    ) -> [MapElementKind: Set<Int>] {
        let ourCodes = ourNumbers(in: rules)
        var painted: [MapElementKind: Set<Int>] = [:]
        for port in ported { painted[port.kind, default: []].insert(port.ours) }
        var out: [MapElementKind: Set<Int>] = [:]
        // Left to the receiver, a claimed building falls to the number of the building.
        for (tag, drawn) in codesByTag where tag != claimedBuilding {
            var most: [MapElementKind: (code: Int, count: Int)] = [:]
            for (key, count) in drawn where count >= fewestToPort {
                guard let (kind, code) = read(key), theirTyp.section(kind, code) == nil else { continue }
                if let held = most[kind], (held.count, code) >= (count, held.code) { continue }
                most[kind] = (code, count)
            }
            for (kind, drawer) in most {
                for number in ourCodes[kind]?[tag] ?? [] where painted[kind]?.contains(number) != true {
                    // The receiver draws by number, so one given off theirs goes back to it. A
                    // port that paints that number gives its picture.
                    let was = WidenedNumber.all.first { $0.kind == kind && $0.now == number }?.was
                    guard was == drawer.code else {
                        out[kind, default: []].insert(number)
                        continue
                    }
                    if painted[kind]?.contains(drawer.code) != true { out[kind, default: []].insert(drawer.code) }
                }
            }
        }
        return out
    }

    static func uncovered(
        codesByTag: [String: [String: Int]],
        rules: RuleSetIndex,
        theirs: TypSource,
        ported: [Ported]
    ) -> [Ported] {
        // The ground takes sections of theirs too.
        let taken = Set(
            ported.map { "\($0.kind.rawValue):\($0.theirs)" }
                + generatedTypes.map { "\($0.kind.rawValue):\($0.theirs)" }
        )
        var out: [String: Ported] = [:]
        // In a settled order, as 2 meanings can draw a picture equally often.
        for tag in codesByTag.keys.sorted() {
            for (key, count) in codesByTag[tag] ?? [:] {
                guard let (kind, code) = read(key),
                    !taken.contains("\(kind.rawValue):\(code)"),
                    draws(theirs.section(kind, code))
                else { continue }
                let held = out["\(kind.rawValue):\(code)"]
                if held == nil || count > held!.witnesses {
                    out["\(kind.rawValue):\(code)"] = Ported(
                        ours: 0,
                        theirs: code,
                        kind: kind,
                        meaning: tag,
                        witnesses: count,
                        width: nil
                    )
                }
            }
        }
        return out.values.sorted {
            ($0.witnesses, $1.kind.rawValue, $1.theirs)
                > ($1.witnesses, $0.kind.rawValue, $0.theirs)
        }
    }

    static func draws(_ section: TypSection?) -> Bool {
        guard let section else { return false }
        let blocks = [section.xpm, section.dayXpm].compactMap { $0 }
        guard !blocks.isEmpty else { return false }
        return blocks.contains { block in
            guard !block.isSolid else { return block.colours.contains { $0 != nil } }
            // Only where a pixel names an opaque colour.
            let opaque = Set(block.palette.filter { $0.colour != nil }.map(\.key))
            guard !opaque.isEmpty else { return false }
            return block.rows.contains { row in
                stride(from: 0, to: row.count, by: max(1, block.charsPerPixel)).contains {
                    at in
                    let start = row.index(row.startIndex, offsetBy: at)
                    let end =
                        row.index(
                            start,
                            offsetBy: max(1, block.charsPerPixel),
                            limitedBy: row.endIndex
                        ) ?? row.endIndex
                    return opaque.contains(String(row[start..<end]))
                }
            }
        }
    }
}

import Foundation

/// What their map leaves to the receiver, and what it draws that no number of ours takes.
enum PortCoverage {
    /// Our numbers for what their map leaves to the receiver, a town say: declared in the TYP, or
    /// the build silences the rule.
    static func leftToTheDevice(
        codesByTag: [String: [String: Int]],
        rules: RuleSetIndex,
        theirTyp: TypSource,
        ported: [PortedCode]
    ) -> [MapElementKind: Set<Int>] {
        let ourCodes = OurNumbers.byMeaning(in: rules)
        var painted: [MapElementKind: Set<Int>] = [:]
        for port in ported { painted[port.kind, default: []].insert(port.ours) }
        var out: [MapElementKind: Set<Int>] = [:]
        // Left to the receiver, a claimed building falls to the building's number.
        for (tag, drawn) in codesByTag where tag != StylePort.claimedBuilding {
            var most: [MapElementKind: (code: Int, count: Int)] = [:]
            for (key, count) in drawn where count >= PortThresholds.fewestToPort {
                guard let (kind, code) = PortKeys.read(key), theirTyp.section(kind, code) == nil else { continue }
                if let held = most[kind], (held.count, code) >= (count, held.code) { continue }
                most[kind] = (code, count)
            }
            for (kind, drawer) in most {
                for number in ourCodes[kind]?[tag] ?? [] where painted[kind]?.contains(number) != true {
                    // The receiver draws by number, so a number given off theirs goes back to it;
                    // a port painting that number gives its picture.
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
        ported: [PortedCode]
    ) -> [PortedCode] {
        // The ground takes sections of theirs too.
        let taken = Set(
            ported.map { "\($0.kind.rawValue):\($0.theirs)" }
                + StylePort.generatedTypes.map { "\($0.kind.rawValue):\($0.theirs)" }
        )
        var out: [String: PortedCode] = [:]
        // Sorted, as 2 meanings can draw a picture equally often.
        for tag in codesByTag.keys.sorted() {
            for (key, count) in codesByTag[tag] ?? [:] {
                guard let (kind, code) = PortKeys.read(key),
                    !taken.contains("\(kind.rawValue):\(code)"),
                    draws(theirs.section(kind, code))
                else { continue }
                let held = out["\(kind.rawValue):\(code)"]
                if held == nil || count > held!.witnesses {
                    out["\(kind.rawValue):\(code)"] = PortedCode(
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

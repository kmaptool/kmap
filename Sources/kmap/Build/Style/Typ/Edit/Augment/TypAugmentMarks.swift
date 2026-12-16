import Foundation

/// The repair marks in a borrowed TYP. A mark moves where the style uses its number.
extension TypAugment {
    /// The sections of `StyleAssets.repairMarks`.
    static let repairTypes: [(kind: MapElementKind, code: Int, what: String)] = [
        (.line, 0x0d, "the repair link"),
        (.point, 0x660b, "the mark on a repair link")
    ]

    /// Distinguishes a copy of the marks from another drawing on the same number.
    static let repairLabel = "Repaired link"

    /// The sections of the rules with this tag go into every TYP of a build.
    static let repairTag = KmapTag.repair

    /// The compiler refuses a file with a note behind the level of a draw-order entry. Old versions
    /// of kmap wrote such notes.
    static func repairedDrawOrder(_ text: String) -> String {
        var inside = false
        var mended = false
        var out: [String] = []
        for line in text.components(separatedBy: "\n") {
            // Any header ends the table, `[end]` or the next block's.
            if let header = TypSource.header(of: line) { inside = header == "[_draworder]" }
            guard inside, line.contains(";"),
                TypSource.sets("Type", line), let cut = line.firstIndex(of: ";")
            else {
                out.append(line)
                continue
            }
            out.append(
                String(line[line.startIndex..<cut])
                    .trimmingCharacters(in: .whitespaces)
            )
            mended = true
        }
        return mended ? out.joined(separator: "\n") : text
    }

    /// The plain line numbers a receiver routes on.
    static let routableLines = 0x01...0x16

    /// The numbers in the rules of kmap. A mark on one would be drawn on every object with it.
    static func numbersInUse(_ kind: MapElementKind, by rules: URL?) -> Set<Int> {
        guard let rules,
            let text = try? String(
                contentsOf: rules.appendingPathComponent(kind.ruleFile),
                encoding: .utf8
            )
        else { return [] }
        var out: Set<Int> = []
        var rest = Substring(text)
        while let open = rest.range(of: "[0x") {
            rest = rest[open.upperBound...]
            let digits = rest.prefix { $0.isHexDigit }
            if let code = Int(digits, radix: 16) { out.insert(code) }
        }
        return out
    }

    /// From the top of the plain range, which styles rarely fill. `routable` puts the numbers that
    /// route first.
    private static func freeCode(
        _ kind: MapElementKind,
        in source: TypSource,
        avoiding taken: Set<Int>,
        routable: Bool = false
    ) -> Int? {
        let range: [Int]
        switch kind {
        case .line:
            range =
                routable
                ? Array(routableLines.reversed()) + Array((0x17...0x3f).reversed())
                : Array((0x01...0x3f).reversed())
        case .polygon: range = Array((0x01...0x7f).reversed())
        case .point: range = Array((0x01...0x7f).reversed()).map { $0 << 8 }
        }
        return range.first { source.section(kind, $0) == nil && !taken.contains($0) }
    }

    /// Verbatim, with the comments of each section.
    static func sections(of fragment: String) -> [(code: Int, text: String)] {
        var out: [(code: Int, text: String)] = []
        let lines = fragment.components(separatedBy: "\n")
        var index = 0

        while index < lines.count {
            let header = lines[index].trimmingCharacters(in: .whitespaces).lowercased()
            guard ["[_line]", "[_point]", "[_polygon]"].contains(header) else {
                index += 1
                continue
            }
            var end = index + 1
            while end < lines.count,
                lines[end].trimmingCharacters(in: .whitespaces).lowercased() != "[end]"
            {
                end += 1
            }
            guard end < lines.count else { break }

            let block = Array(lines[index...end])
            if let code = block.compactMap(typeCode(of:)).first {
                out.append((code, block.joined(separator: "\n")))
            }
            index = end + 1
        }
        return out
    }

    static func typeCode(of line: String) -> Int? {
        guard let (key, value) = TypSource.entry(of: line), key.caseInsensitiveCompare("Type") == .orderedSame
        else { return nil }
        return TypSource.decodedInteger(value.split(separator: ";").first.map(String.init) ?? "")
    }

    /// The marks to add, and those moved off a number in use by the style.
    static func marks(
        in source: TypSource,
        rules: URL?
    ) -> (wanted: [(kind: MapElementKind, code: Int, what: String)], moved: [MapElementKind: [Int: Int]]) {
        var moved: [MapElementKind: [Int: Int]] = [:]
        var wanted: [(kind: MapElementKind, code: Int, what: String)] = []
        for mark in repairTypes {
            guard let taken = source.section(mark.kind, mark.code) else {
                wanted.append(mark)
                continue
            }
            // With this label it is a copy of the mark, and the style keeps its drawing. Any other
            // section has another meaning, as 0x0d for a pedestrian street.
            if taken.englishLabel == Self.repairLabel { continue }
            let inUse = numbersInUse(mark.kind, by: rules).subtracting([mark.code])
            guard
                let free = freeCode(
                    mark.kind,
                    in: source,
                    avoiding: inUse,
                    routable: mark.kind == .line
                )
            else { continue }
            moved[mark.kind, default: [:]][mark.code] = free
            wanted.append((mark.kind, free, mark.what))
        }
        return (wanted, moved)
    }
}

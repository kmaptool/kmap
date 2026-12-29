import Foundation

/// The marks of kmap that a TYP lacks. A mark moves where the style uses its number.
struct TypMarks {
    typealias Wanted = (kind: MapElementKind, code: Int, what: String)

    /// The plain numbers that a device routes on.
    static let routableLines = 0x01...0x16
    /// The sections of Assets/map-marks.txt, with the comments in them.
    private static let drawings = TypSource.parse(StyleAssets.mapMarks)

    /// On the numbers they moved to.
    private(set) var wanted: [Wanted] = []
    /// Old code to new.
    private(set) var moved: [MapElementKind: [Int: Int]] = [:]

    init() {}

    init(in source: TypSource, rules: URL?) {
        // A mark that the style draws is left to it.
        for mark in MapMark.all where !mark.isDrawn(in: source) {
            let inUse = RuleNumbers.inUse(mark.kind, by: rules)
                .union(wanted.filter { $0.kind == mark.kind }.map(\.code))
            guard source.section(mark.kind, mark.code) != nil || inUse.contains(mark.code) else {
                wanted.append((mark.kind, mark.code, mark.what))
                continue
            }
            guard let free = Self.freeCode(mark.kind, in: source, avoiding: inUse) else { continue }
            moved[mark.kind, default: [:]][mark.code] = free
            wanted.append((mark.kind, free, mark.what))
        }
    }

    /// For the log.
    var notes: [String] {
        wanted.map { mark in
            let old = moved[mark.kind]?.first { $0.value == mark.code }?.key
            return "\(TypeMeaning.hex(mark.code)) — \(mark.what)"
                + (old.map { " (moved off \(TypeMeaning.hex($0)), which this style already uses)" } ?? "")
        }
    }

    /// Under the numbers they have here. A page kept byte for byte has no Cyrillic, so such labels
    /// are left out.
    func sections(byteForByte: Bool) -> [String] {
        Self.drawings.sections.compactMap { drawing in
            let new = moved.values.compactMap { $0[drawing.code] }.first
            guard new != nil || wanted.contains(where: { $0.code == drawing.code }) else { return nil }
            var lines = Self.drawings.lines[drawing.lines].map { line in
                new != nil && TypSyntax.typeCode(of: line) != nil ? "Type=" + TypeMeaning.hex(new ?? 0) : line
            }
            if byteForByte { lines.removeAll { $0.unicodeScalars.contains { $0.value > 0xFF } } }
            return lines.joined(separator: "\n")
        }
    }

    /// From the top of the plain range, which styles rarely fill. For a line, routable numbers go
    /// first.
    private static func freeCode(_ kind: MapElementKind, in source: TypSource, avoiding taken: Set<Int>) -> Int? {
        let range: [Int]
        switch kind {
        case .line: range = Array(routableLines.reversed()) + Array((0x17...0x3f).reversed())
        case .polygon: range = Array((0x01...0x7f).reversed())
        case .point: range = (0x01...0x7f).reversed().map { $0 << 8 }
        }
        return range.first { source.section(kind, $0) == nil && !taken.contains($0) }
    }
}

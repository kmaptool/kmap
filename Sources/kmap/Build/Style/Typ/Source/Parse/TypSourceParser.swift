import Foundation

/// A pass over the lines of a TYP source: the identity, the sections, the draw order, and the codes
/// left unstyled on purpose.
struct TypSourceParser {
    private let lines: [String]
    private var index = 0
    /// Those above a header belong to its section.
    private var pendingComments: [String] = []
    private var familyID: Int?
    private var productID: Int?
    private var codePage: Int?
    private var sections: [TypSection] = []
    private var drawOrder: [(code: Int, level: Int)] = []
    private var unstyled: [MapElementKind: Set<Int>] = [:]

    /// The trailing blank is kept, so that an edited file still ends with a newline.
    init(_ text: String) {
        lines = TextLines.keepingTrailingBlank(text)
    }

    mutating func parse() -> TypSource {
        while index < lines.count { step() }
        return TypSource(
            lines: lines,
            familyID: familyID,
            productID: productID,
            codePage: codePage,
            sections: sections,
            drawOrder: drawOrder,
            deliberatelyUnstyled: unstyled
        )
    }

    /// 1 line: a blank, a comment, or a header with the block under it.
    private mutating func step() {
        let line = lines[index].trimmingCharacters(in: .whitespaces)
        if line.hasPrefix(";") {
            if let marker = UnstyledMarker(line) { unstyled[marker.kind, default: []].formUnion(marker.codes) }
            pendingComments.append(line)
            index += 1
            return
        }
        defer { pendingComments.removeAll() }
        guard TypSyntax.passingSymbols(line).hasPrefix("[") else {
            index += 1
            return
        }
        let (end, next) = TypSyntax.blockEnd(of: lines, from: index)
        read(
            header: TypSyntax.header(of: line) ?? line.lowercased(),
            body: Array(lines[(index + 1)..<end]),
            spanning: index..<next
        )
        index = next
    }

    private mutating func read(header: String, body: [String], spanning span: Range<Int>) {
        switch header {
        case "[_id]": readIdentity(body)
        case "[_draworder]": drawOrder = Self.drawOrder(body)
        case "[_point]": readSection(.point, body, spanning: span)
        case "[_line]": readSection(.line, body, spanning: span)
        case "[_polygon]": readSection(.polygon, body, spanning: span)
        default: break
        }
    }

    private mutating func readSection(_ kind: MapElementKind, _ body: [String], spanning span: Range<Int>) {
        var reader = TypSectionReader(kind: kind, leadingComments: pendingComments)
        reader.read(body)
        if let section = reader.section(lines: span) { sections.append(section) }
    }

    /// With a note after a number, as in `TypInfo`.
    private mutating func readIdentity(_ body: [String]) {
        for line in body {
            guard let (key, noted) = TypSyntax.keyValue(line) else { continue }
            let number = TypNumber.decoded(TypSyntax.stripComment(noted))
            switch key.uppercased() {
            case "FID": familyID = number
            case "PRODUCTCODE": productID = number
            case "CODEPAGE": codePage = number
            default: break
            }
        }
    }

    /// `Type=0x04b,1`: a code and its level, 0 where none is given.
    private static func drawOrder(_ body: [String]) -> [(code: Int, level: Int)] {
        body.compactMap { raw in
            let line = TypSyntax.stripComment(raw).trimmingCharacters(in: .whitespaces)
            guard let (key, value) = TypSyntax.keyValue(line), key.uppercased() == "TYPE" else { return nil }
            let parts = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let first = parts.first, let code = TypNumber.decoded(first) else { return nil }
            return (code, parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
        }
    }
}

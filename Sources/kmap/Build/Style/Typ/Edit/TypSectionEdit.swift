import Foundation

/// Adds and removes sections.
enum TypSectionEdit {
    /// Magenta, which no map uses, so a new section shows.
    static let placeholderColour = "#FF00FF"

    /// A polygon goes into the draw order too, or it is not drawn.
    /// - Throws: `TypEditError.alreadyThere`.
    static func addSection(
        in source: TypSource,
        kind: MapElementKind,
        code: Int,
        colour: String = placeholderColour,
        label: String? = nil,
        drawOrderLevel: Int? = nil
    ) throws -> String {
        guard source.section(kind, code) == nil else { throw TypEditError.alreadyThere(kind, code) }
        var lines = source.lines
        if kind == .polygon { DrawOrderEdit.insert(code, into: &lines, level: drawOrderLevel) }
        if let last = lines.last, !last.isEmpty { lines.append("") }
        lines += newSection(kind: kind, code: code, colour: colour, label: label) + [""]
        return lines.joined(separator: "\n")
    }

    /// With 1 blank line beside it and its entries in the draw order. The comments above stay, as
    /// one may be a divider.
    static func removeSection(in source: TypSource, kind: MapElementKind, code: Int) throws -> String {
        guard let section = source.section(kind, code) else { throw TypEditError.noSuchSection(kind, code) }
        func isBlank(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).isEmpty }
        var lines = source.lines
        var range = section.lines
        if range.upperBound < lines.count, isBlank(lines[range.upperBound]) {
            range = range.lowerBound..<range.upperBound + 1
        } else if range.lowerBound > 0, isBlank(lines[range.lowerBound - 1]) {
            range = range.lowerBound - 1..<range.upperBound
        }
        lines.removeSubrange(range)
        if kind == .polygon { DrawOrderTable.remove(code, from: &lines) }
        return lines.joined(separator: "\n")
    }

    private static func newSection(kind: MapElementKind, code: Int, colour: String, label: String?) -> [String] {
        var out = [
            kind.typSection, "Type=\(TypeMeaning.hex(code))",
            "; Added by kmap. Magenta until it is drawn: a new section is not a finished one."
        ]
        switch kind {
        case .point: out += hollowSquare(colour)
        case .line: out += ["Xpm=\"0 0 1 0\"", "\"a c \(colour)\"", "LineWidth=2"]
        case .polygon: out += ["Xpm=\"0 0 1 0\"", "\"a c \(colour)\""]
        }
        if let label, !label.isEmpty { out.append("String=0x00,\(label)") }
        return out + ["[end]"]
    }

    /// 20 x 20, the usual size of an icon.
    private static func hollowSquare(_ colour: String) -> [String] {
        let side = 20
        let edge = String(repeating: "a", count: side)
        let inside = "a" + String(repeating: ".", count: side - 2) + "a"
        let rows = [edge] + [String](repeating: inside, count: side - 2) + [edge]
        return ["DayXpm=\"\(side) \(side) 2 1\"", "\"a c \(colour)\"", "\". c none\""] + rows.map { "\"\($0)\"" }
    }
}

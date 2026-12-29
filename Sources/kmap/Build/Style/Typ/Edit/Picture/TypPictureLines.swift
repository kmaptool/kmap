import Foundation

/// The lines of the pictures of a section.
enum TypPictureLines {
    /// The last block of the tag, as mkgmap takes the last. Nil is the day picture.
    static func range(in source: TypSource, section: TypSection, tag: String? = nil) -> Range<Int>? {
        ranges(in: source, section: section, tag: tag).last
    }

    /// For every block of the tag, with its quoted lines.
    static func ranges(in source: TypSource, section: TypSection, tag: String? = nil) -> [Range<Int>] {
        let wanted = (tag ?? dayTag(of: section)).lowercased()
        return section.lines.compactMap { number in
            guard Self.tag(of: source.lines[number])?.lowercased() == wanted else { return nil }
            return number..<XpmReader.end(of: source.lines, from: number + 1, before: section.lines.upperBound)
        }
    }

    /// A plain `Xpm=` of a point is its day picture, as for mkgmap.
    static func dayTag(of section: TypSection) -> String {
        section.kind == .point && section.dayXpm != nil ? "DayXpm" : "Xpm"
    }

    /// Nil where the line opens no picture.
    static func tag(of line: String) -> String? {
        ["DayXpm", "NightXpm", "Xpm"].first { TypSyntax.sets($0, line) }
    }

    static func block(of section: TypSection, tag: String?) -> XpmBlock? {
        switch tag?.lowercased() {
        case "nightxpm": return section.nightXpm
        case "dayxpm": return section.dayXpm
        case "xpm": return section.xpm
        default: return section.dayXpm ?? section.xpm
        }
    }

    /// With the tag and the indentation of the old lines.
    static func rendered(_ block: XpmBlock, over range: Range<Int>, in lines: [String]) -> [String] {
        let first = lines[range.lowerBound]
        return rendered(block, tag: tag(of: first) ?? "Xpm", indent: TypSyntax.indentation(of: first))
    }

    static func rendered(_ block: XpmBlock, tag: String, indent: String = "") -> [String] {
        let header = "\(tag)=\"\(block.width) \(block.height) \(block.declaredColours) \(block.charsPerPixel)\""
        let palette = block.palette.map { "\"\($0.key) c \($0.colour ?? "none")\"" }
        return ([header] + palette + block.rows.map { "\"\($0)\"" }).map { indent + $0 }
    }
}

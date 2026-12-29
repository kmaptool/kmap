import Foundation

/// Edits the label of a section: its text, size and colour.
enum TypLabelEdit {
    /// In place, or after the last `String=` for a new language.
    static func setLabel(
        in source: TypSource,
        kind: MapElementKind,
        code: Int,
        language: Int,
        to text: String
    ) throws -> String {
        guard let section = source.section(kind, code) else { throw TypEditError.noSuchSection(kind, code) }
        let entry = "String=\(String(format: "0x%02x", language)),\(text)"
        var lines = source.lines
        // `String1=`, the spelling of other tools, is a label too.
        let labels = section.lines.filter {
            TypSyntax.entry(of: lines[$0])?.key.lowercased().hasPrefix("string") == true
        }
        let own = labels.first {
            TypSyntax.entry(of: lines[$0]).map { TypSyntax.label(in: $0.value).language } == language
        }
        if let own {
            lines[own] = TypSyntax.indentation(of: lines[own]) + entry
        } else if let last = labels.last {
            lines.insert(TypSyntax.indentation(of: lines[last]) + entry, at: last + 1)
        } else {
            lines.insert(entry, at: TypSyntax.closingLine(of: section, in: lines))
        }
        return lines.joined(separator: "\n")
    }

    /// Without the tag the device chooses the size.
    static func setFontStyle(
        in source: TypSource,
        kind: MapElementKind,
        code: Int,
        to style: String?
    ) throws -> String {
        try setTag("FontStyle", in: source, kind: kind, code: code, to: style)
    }

    /// Of the label, not of the element. Without the tag the device chooses the colour.
    static func setLabelColour(
        in source: TypSource,
        kind: MapElementKind,
        code: Int,
        night: Bool,
        to colour: String?
    ) throws -> String {
        // The compiler refuses `none` here.
        let value = try colour.map { colour -> String in
            let value = try TypColourEdit.normalized(colour)
            guard value != "none" else { throw TypEditError.notAColour(colour) }
            return value
        }
        return try setTag(night ? "NightCustomColor" : "DayCustomColor", in: source, kind: kind, code: code, to: value)
    }

    /// Replaces the tag, adds it at the end of the section, or removes it for nil.
    private static func setTag(
        _ tag: String,
        in source: TypSource,
        kind: MapElementKind,
        code: Int,
        to value: String?
    ) throws -> String {
        guard let section = source.section(kind, code) else { throw TypEditError.noSuchSection(kind, code) }
        var lines = source.lines
        let matching = section.lines.filter { TypSyntax.sets(tag, lines[$0]) }
        if let value {
            // mkgmap takes the last.
            if let last = matching.last {
                lines[last] = TypSyntax.indentation(of: lines[last]) + "\(tag)=\(value)"
            } else {
                let end = TypSyntax.closingLine(of: section, in: lines)
                lines.insert(TypSyntax.indentation(of: lines[end - 1]) + "\(tag)=\(value)", at: end)
            }
        } else {
            for at in matching.reversed() { lines.remove(at: at) }
        }
        return lines.joined(separator: "\n")
    }
}

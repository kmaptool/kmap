import Foundation

/// Keeps only the day or the night drawing of a TYP: the label colour, the 2nd picture of a point,
/// the 2nd half of any other palette.
enum TypThemeEdit {
    /// - Returns: the text, and how many sections were changed.
    static func keeping(_ wanted: TypTheme, in text: String) -> (text: String, elements: Int) {
        guard wanted != .all else { return (text, 0) }
        let source = TypSource.parse(text)
        var lines = source.lines
        var elements = 0
        // Bottom up, so the line numbers above stay valid.
        for section in source.sections.sorted(by: { $0.lines.lowerBound > $1.lines.lowerBound }) {
            let night = nightBlockEdits(section, in: source, keeping: wanted)
            var edits = labelColourEdits(section, in: source, keeping: wanted) + night.edits
            if section.kind != .point, !night.dayPictureReplaced,
                let edit = paletteHalfEdit(section, in: source, keeping: wanted)
            {
                edits.append(edit)
            }
            for edit in edits.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
                lines.replaceSubrange(edit.range, with: edit.replacement)
            }
            if !edits.isEmpty { elements += 1 }
        }
        return (lines.joined(separator: "\n"), elements)
    }

    /// By night the label takes the night colour, by day the night line goes.
    static func labelColourEdits(
        _ section: TypSection,
        in source: TypSource,
        keeping wanted: TypTheme
    ) -> [TypLineEdit] {
        let night = section.lines.filter { TypSyntax.sets("NightCustomColor", source.lines[$0]) }
        guard wanted == .night, !night.isEmpty else { return night.map { .removal($0..<$0 + 1) } }
        // The compiler takes the later of 2 DayCustomColor lines, so the original goes.
        let day = section.lines.filter { TypSyntax.sets("DayCustomColor", source.lines[$0]) }
        return night.map { number in
            let line = source.lines[number]
            let value = TypSyntax.entry(of: line)?.value ?? ""
            return TypLineEdit(
                range: number..<number + 1,
                replacement: [TypSyntax.indentation(of: line) + "DayCustomColor=" + value]
            )
        } + day.map { .removal($0..<$0 + 1) }
    }

    /// By day the night picture goes, by night it replaces the day one. All its blocks go, as
    /// one left over would be drawn after dark.
    static func nightBlockEdits(
        _ section: TypSection,
        in source: TypSource,
        keeping wanted: TypTheme
    ) -> (edits: [TypLineEdit], dayPictureReplaced: Bool) {
        let ranges = TypPictureLines.ranges(in: source, section: section, tag: "NightXpm")
        guard let last = ranges.last, let night = section.nightXpm else {
            return (ranges.map(TypLineEdit.removal), false)
        }
        let dayTag = section.dayXpm != nil ? "DayXpm" : "Xpm"
        if wanted == .night, let day = TypPictureLines.range(in: source, section: section, tag: dayTag) {
            let drawn = TypPictureLines.rendered(night, over: day, in: source.lines)
            return (ranges.map(TypLineEdit.removal) + [TypLineEdit(range: day, replacement: drawn)], true)
        }
        guard section.dayXpm == nil, section.xpm == nil else { return (ranges.map(TypLineEdit.removal), false) }
        // mkgmap fails on a point with a night picture alone, so it becomes the day one.
        let indent = TypSyntax.indentation(of: source.lines[last.lowerBound])
        let drawn = TypPictureLines.rendered(night, tag: "Xpm", indent: indent)
        return (ranges.dropLast().map(TypLineEdit.removal) + [TypLineEdit(range: last, replacement: drawn)], true)
    }

    static func paletteHalfEdit(
        _ section: TypSection,
        in source: TypSource,
        keeping wanted: TypTheme
    ) -> TypLineEdit? {
        guard let half = PaletteHalves(of: section), let range = TypPictureLines.range(in: source, section: section)
        else { return nil }
        let drawn = TypPictureLines.rendered(half.keeping(wanted), over: range, in: source.lines)
        return TypLineEdit(range: range, replacement: drawn)
    }
}

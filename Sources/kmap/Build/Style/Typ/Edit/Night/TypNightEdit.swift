import Foundation

/// Gives a section a night drawing.
enum TypNightEdit {
    /// A solid gets 2 colours of 1, a pattern or a cased line 4 of 2, as copies of the day ones.
    /// The pixels stay. A point gets a 2nd picture.
    static func addNightColours(in source: TypSource, kind: MapElementKind, code: Int) throws -> String {
        guard let section = source.section(kind, code) else { throw TypEditError.noSuchSection(kind, code) }
        guard kind != .point else { return try addNightPicture(in: source, code: code) }
        guard let block = section.xpm else { throw TypEditError.noPicture(code) }
        guard section.colourSlots.night.isEmpty else { throw TypEditError.alreadyThere(kind, code) }
        // The compiler documents no other shape.
        let dayCount = section.colourSlots.day.count
        guard block.palette.count == dayCount, dayCount == 2 || (dayCount == 1 && block.isSolid) else {
            throw TypEditError.noNightForm(code)
        }
        guard let keys = nightKeys(for: block) else { throw TypEditError.noPicture(code) }
        let grown = zip(keys, block.palette).reduce(block) { $0.adding((key: $1.0, colour: $1.1.colour)) }
        return try TypPictureEdit.setPicture(in: source, kind: kind, code: code, to: grown, tag: "Xpm")
    }

    static func addNightPicture(in source: TypSource, code: Int) throws -> String {
        guard let section = source.section(.point, code) else { throw TypEditError.noSuchSection(.point, code) }
        guard let day = section.dayXpm ?? section.xpm else { throw TypEditError.noPicture(code) }
        guard section.nightXpm == nil else { throw TypEditError.alreadyThere(.point, code) }
        guard let range = TypPictureLines.range(in: source, section: section) else {
            throw TypEditError.noPicture(code)
        }
        var lines = source.lines
        let indent = TypSyntax.indentation(of: lines[range.lowerBound])
        let night = TypPictureLines.rendered(day, tag: "NightXpm", indent: indent)
        lines.insert(
            contentsOf: [indent + "; The same drawing after dark. Only the colours differ."] + night,
            at: range.upperBound
        )
        return lines.joined(separator: "\n")
    }

    /// mkgmap fails on a point with a night picture alone, so it becomes the day picture too.
    static func givingNightOnlyPointsADay(_ text: String) -> String {
        let source = TypSource.parse(text)
        let lonely = source.sections.filter {
            $0.kind == .point && $0.dayXpm == nil && $0.xpm == nil && $0.nightXpm != nil
        }
        guard !lonely.isEmpty else { return text }
        var lines = source.lines
        // Bottom up, so the line numbers above stay valid.
        for section in lonely.sorted(by: { $0.lines.lowerBound > $1.lines.lowerBound }) {
            guard let night = section.nightXpm,
                let range = TypPictureLines.range(in: source, section: section, tag: "NightXpm")
            else { continue }
            let indent = TypSyntax.indentation(of: lines[range.lowerBound])
            lines.insert(contentsOf: TypPictureLines.rendered(night, tag: "Xpm", indent: indent), at: range.lowerBound)
        }
        return lines.joined(separator: "\n")
    }

    /// A new key per colour: `2` after `1`, `3` and `4` after a pair, others where those are taken.
    private static func nightKeys(for block: XpmBlock) -> [String]? {
        let count = block.palette.count
        let used = Set(block.palette.map(\.key))
        let usual = (count + 1...count * 2).map(String.init)
        var keys: [String] = []
        for key in usual + XpmKey.alphabet.map(String.init) where keys.count < count {
            if !used.contains(key), !keys.contains(key), key.count == max(1, block.charsPerPixel) { keys.append(key) }
        }
        return keys.count == count ? keys : nil
    }
}

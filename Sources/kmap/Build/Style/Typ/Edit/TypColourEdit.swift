import Foundation

/// Edits 1 colour of a section. Every other line of the file stays as it is.
enum TypColourEdit {
    /// The key of the entry stays, as the pixel rows refer to it.
    /// - Parameter tag: the `Xpm` block; nil is the day picture.
    /// - Throws: `TypEditError`.
    static func setColour(
        in source: TypSource,
        kind: MapElementKind,
        code: Int,
        colourIndex: Int,
        to colour: String?,
        tag: String? = nil
    ) throws -> String {
        guard let section = source.section(kind, code) else { throw TypEditError.noSuchSection(kind, code) }
        let value = try normalized(colour)
        let lineNumbers = paletteLineNumbers(in: source, section: section, tag: tag)
        guard let block = TypPictureLines.block(of: section, tag: tag), lineNumbers.indices.contains(colourIndex),
            let key = paletteKey(of: source.lines[lineNumbers[colourIndex]], width: max(1, block.charsPerPixel))
        else { throw TypEditError.noSuchColour(code, colourIndex) }

        let kept = keepingAlpha(value, typed: colour, of: block.palette[safe: colourIndex]?.colour) ?? "none"
        var lines = source.lines
        let at = lineNumbers[colourIndex]
        lines[at] = TypSyntax.indentation(of: lines[at]) + "\"\(key) c \(kept)\""
        let edited = lines.joined(separator: "\n")
        // Refused here, not at the next build. Read back, as a clear alpha counts as clear.
        if kind != .point, let after = TypSource.parse(edited).section(kind, code),
            let colours = TypPictureLines.block(of: after, tag: tag)?.colours,
            let refused = TypColourRules.refusal(of: colours)
        {
            throw refused
        }
        return edited
    }

    /// `#RRGGBB` in upper case, or `none`. An alpha of 00 is clear, and FF is dropped.
    static func normalized(_ colour: String?) throws -> String {
        guard let text = colour?.trimmingCharacters(in: .whitespaces), text.lowercased() != "none" else {
            return "none"
        }
        guard RGB(hex: text) != nil else { throw TypEditError.notAColour(text) }
        return XpmAlpha.laid(nil, on: "#" + text.replacingOccurrences(of: "#", with: "").uppercased()) ?? "none"
    }

    /// The new colour takes the old alpha where `typed` has none.
    static func keepingAlpha(_ colour: String, typed: String?, of old: String?) -> String? {
        let digits = (typed ?? "").filter { $0.isASCII && $0.isHexDigit }
        guard colour.count == 7, digits.count == 6, let old, old.count == 9, RGB(hex: old) != nil else {
            return colour == "none" ? nil : colour
        }
        return colour + old.suffix(2)
    }

    private static func paletteLineNumbers(in source: TypSource, section: TypSection, tag: String?) -> [Int] {
        guard let extent = TypPictureLines.range(in: source, section: section, tag: tag),
            let block = TypPictureLines.block(of: section, tag: tag)
        else { return [] }
        var out: [Int] = []
        for number in extent.dropFirst() where out.count < block.declaredColours {
            let line = source.lines[number].trimmingCharacters(in: .whitespaces)
            // A line it could not read is a row.
            if XpmReader.paletteEntry(line, keyLength: block.charsPerPixel) != nil { out.append(number) }
        }
        return out
    }

    /// By width, as a key may be any character, also a space or a semicolon.
    private static func paletteKey(of line: String, width: Int) -> String? {
        let body = line.trimmingCharacters(in: .whitespaces).dropFirst()
        return body.count >= width + 2 ? String(body.prefix(width)) : nil
    }
}

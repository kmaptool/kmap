import Foundation

/// The texts of a `.gpi` as bytes of its code page.
struct GPIText {
    /// The length of a text is a number of 16 bits.
    static let mostBytes = Int(UInt16.max)

    private static let unknown = UInt8(ascii: "?")

    let codePage: Int

    /// A character that the page lacks is written as on a map, or as "?". A longer text is cut
    /// after its last whole character within `mostBytes`.
    func bytes(of text: String) -> [UInt8] {
        if let whole = CodePageEncoder.encode(text, codePage: codePage), whole.count <= Self.mostBytes { return whole }
        var kept: [UInt8] = []
        for character in text {
            let next = bytes(of: character) ?? transliterated(character) ?? [Self.unknown]
            guard kept.count + next.count <= Self.mostBytes else { break }
            kept += next
        }
        return kept
    }

    /// The first text whose letters are all in the page, or else most of them. Without the
    /// characters that a map loses too.
    func readable(of texts: [String]) -> String? {
        let texts = texts.map {
            printable($0).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return texts.first { $0.contains(where: isJudged) && holdsAll(of: $0) } ?? texts.first(where: holdsMost)
    }

    private func printable(_ text: String) -> String {
        guard codePage != CodePage.utf8, UnprintableText.isIn(text) else { return text }
        return UnprintableText.printable(text, keepingJoiners: false)
    }

    /// Symbols are not, as in the names of a map.
    private func isJudged(_ character: Character) -> Bool { character.isLetter || character.isNumber }

    private func holdsAll(of text: String) -> Bool {
        CodePageEncoder.encode(text, codePage: codePage) != nil
            || text.allSatisfy { !isJudged($0) || bytes(of: $0) != nil }
    }

    /// A number does not make a text readable.
    private func holdsMost(of text: String) -> Bool {
        let letters = text.filter(\.isLetter)
        return 2 * letters.count { bytes(of: $0) != nil } > letters.count
    }

    /// Of a script foreign to the page.
    private func transliterated(_ character: Character) -> [UInt8]? {
        var out: [UInt8] = []
        for scalar in String(character).precomposedStringWithCanonicalMapping.unicodeScalars
        where scalar.properties.generalCategory != .nonspacingMark {
            guard
                let bytes = MkgmapSpellings.foreign(scalar, codePage: codePage)
                    .flatMap({ CodePageEncoder.encode($0, codePage: codePage) })
            else { return nil }
            out += bytes
        }
        return out.isEmpty ? nil : out
    }

    /// Nil for a letter that does not read on the page.
    private func bytes(of character: Character) -> [UInt8]? {
        if let own = CodePageEncoder.encode(String(character), codePage: codePage) { return own }
        // Before the decomposition: an accent alone is a space and a mark.
        if character.unicodeScalars.count == 1, let spelled = character.unicodeScalars.first.flatMap(spelled) {
            return spelled
        }
        let parts = String(character).decomposedStringWithCompatibilityMapping.unicodeScalars
        var out: [UInt8] = []
        for part in parts {
            if part.properties.generalCategory == .nonspacingMark {
                // A letter is legible without its marks. Another sign, as one crossed out, is not.
                guard isJudged(character) || part.properties.canonicalCombiningClass == .notReordered else {
                    return nil
                }
                continue
            }
            guard let bytes = CodePageEncoder.encode(String(part), codePage: codePage) ?? spelled(part) else {
                return nil
            }
            out += bytes
        }
        return out.isEmpty ? nil : out
    }

    private func spelled(_ scalar: Unicode.Scalar) -> [UInt8]? {
        MkgmapSpellings.of(scalar).flatMap { CodePageEncoder.encode($0, codePage: codePage) }
    }
}

import Foundation

/// Characters that mkgmap draws as "?".
enum UnprintableText {
    private static let labelKeys = [
        "name", "int_name", "alt_name", "old_name", "official_name", "short_name", "description", "brand", "operator"
    ]

    static func isIn(_ text: String) -> Bool {
        var utf8 = text.utf8.makeIterator()
        while let byte = utf8.next() {
            switch byte {
            // Combining accents, emoji and their tags.
            case 0xCC, 0xF0, 0xF3: return true
            // Zero-width marks, symbols and the byte-order mark, among others.
            case 0xE2, 0xEF: return text.unicodeScalars.contains(where: isUnprintable)
            default: continue
            }
        }
        return false
    }

    /// The Arabic page has the joiners and the direction marks. Returns whether a tag was changed.
    static func drop(from tags: inout [(String, String)], keepingJoiners: Bool) -> Bool {
        var isChanged = false
        for i in tags.indices where isLabel(tags[i].0) && isIn(tags[i].1) {
            let text = printable(tags[i].1, keepingJoiners: keepingJoiners)
            // By the bytes: a string equals its composed form.
            guard !text.utf8.elementsEqual(tags[i].1.utf8) else { continue }
            tags[i].1 = text
            isChanged = true
        }
        return isChanged
    }

    /// The text without them. The spaces beside them go too.
    static func printable(_ text: String, keepingJoiners: Bool) -> String {
        // A letter with a mark becomes 1 scalar where Unicode has it.
        let composed = text.precomposedStringWithCanonicalMapping.unicodeScalars
        let kept = composed.filter { !isUnprintable($0) || (keepingJoiners && isArabicMark($0)) }
        return self.text(withoutLooseJoiners: Array(kept)).split(separator: " ").joined(separator: " ")
    }

    private static func isLabel(_ key: String) -> Bool {
        labelKeys.contains { key == $0 || key.hasPrefix($0 + ":") }
    }

    private static func isUnprintable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0300, 0x0301,  // stress marks
            0x200B...0x200F, 0x202A...0x202E, 0x2060...0x206F, 0xFE00...0xFE0F, 0xFEFF,  // invisible
            0x20E3, 0x2139, 0x2600...0x27BF, 0x2B00...0x2BFF,  // keycap, symbols and dingbats
            0x1F000...0x1FAFF, 0xE0020...0xE007F:  // emoji and their tags
            return true
        default: return false
        }
    }

    private static func isArabicMark(_ scalar: Unicode.Scalar) -> Bool { 0x200C...0x200F ~= scalar.value }

    private static func isJoiner(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value == 0x200C || scalar.value == 0x200D
    }

    /// A joiner without letters on both sides is left by an emoji. Of several in a row 1 is kept.
    private static func text(withoutLooseJoiners scalars: [Unicode.Scalar]) -> String {
        var out = String.UnicodeScalarView()
        var joiner: Unicode.Scalar?
        for scalar in scalars {
            if isJoiner(scalar) {
                joiner = joiner ?? scalar
                continue
            }
            if let joiner, scalar.properties.isAlphabetic, out.last?.properties.isAlphabetic == true {
                out.append(joiner)
            }
            joiner = nil
            out.append(scalar)
        }
        return String(out)
    }
}

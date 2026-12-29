import Foundation

/// The charset names of a TYP source, from a `-*- coding: X -*-` or a CodePage line.
enum TypCharset {
    /// The Emacs spellings, as Java names them. `cyrillic-alternativnyj` differs from cp866 in a
    /// few signs, and Java has no charset for it.
    private static let emacsNames = [
        "latin-0": "iso-8859-15", "latin-1": "iso-8859-1", "iso-latin-1": "iso-8859-1", "latin-2": "iso-8859-2",
        "iso-latin-2": "iso-8859-2", "latin-3": "iso-8859-3", "iso-latin-3": "iso-8859-3", "latin-4": "iso-8859-4",
        "iso-latin-4": "iso-8859-4", "latin-5": "iso-8859-9", "iso-latin-5": "iso-8859-9", "latin-7": "iso-8859-13",
        "iso-latin-7": "iso-8859-13", "iso-latin-9": "iso-8859-15",
        "latin-10": "iso-8859-16", "iso-latin-10": "iso-8859-16", "cyrillic-iso-8bit": "iso-8859-5",
        "cyrillic-koi8": "koi8-r", "cp878": "koi8-r", "cyrillic-alternativnyj": "cp866", "alternativnyj": "cp866",
        "greek-iso-8bit": "iso-8859-7", "hebrew-iso-8bit": "iso-8859-8", "iso-8859-8-i": "iso-8859-8",
        "iso-8859-8-e": "iso-8859-8", "utf-8-with-signature": "utf-8", "mule-utf-8": "utf-8"
    ]

    private static let lineEndings = ["-unix", "-dos", "-mac"]

    /// Valid names that are no charset of Java.
    private static let unknown: Set<String> = [
        "cp65001", "windows-65001", "iso-8859-10", "iso-8859-12", "iso-8859-14", "iso8859-10", "iso8859-11",
        "iso8859-12", "iso8859-14", "iso8859-16", "iso8859_10", "iso8859_12", "iso8859_14"
    ]

    /// Of a coding line, in lower case, maybe empty. Nil for any other line. The match is
    /// case-sensitive as in mkgmap, and the name ends at a space.
    static func name(in line: String) -> String? {
        guard let at = line.range(of: "-*- coding:") else { return nil }
        // As the trim of Java: control characters and the space.
        func blank(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { $0.value <= 0x20 } }
        var rest = line[at.upperBound...].drop(while: blank)
        while let last = rest.last, blank(last) { rest = rest.dropLast() }
        return String(rest.prefix { $0 != " " }).lowercased()
    }

    /// The corrected name: up to the first character that no charset name has, without the line
    /// endings of Emacs, in the spelling of Java.
    static func clean(_ raw: String) -> String {
        var name = String(raw.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || "+.:_-".contains($0)) })
        for ending in lineEndings where name.hasSuffix(ending) { name.removeLast(ending.count) }
        guard let first = name.first, first.isLetter || first.isNumber else { return "" }
        for spelling in ["iso8859-", "iso8859_"] where name.hasPrefix(spelling) {
            name = "iso-8859-" + name.dropFirst(spelling.count)
        }
        return emacsNames[name] ?? name
    }

    /// A valid name not known to be wrong passes, as in mkgmap.
    static func javaReads(_ name: String) -> Bool {
        func alphanumeric(_ c: Unicode.Scalar) -> Bool {
            c.isASCII && (c.properties.isAlphabetic || ("0"..."9").contains(c))
        }
        guard let first = name.unicodeScalars.first, alphanumeric(first),
            name.unicodeScalars.allSatisfy({ alphanumeric($0) || "-+.:_".unicodeScalars.contains($0) })
        else { return false }
        return emacsNames[name] == nil && !unknown.contains(name) && !lineEndings.contains(where: name.hasSuffix)
    }

    /// The page of a CodePage line that mkgmap requests from Java: a number, or a `cpN` name.
    static func page(in value: String) -> Int? {
        let plain = value.trimmingCharacters(in: .whitespaces)
        if let page = TypNumber.decoded(plain) { return page }
        // As Java names it: digits only, no sign or leading 0. 65001 is no `cp` name.
        let digits = plain.dropFirst(2)
        guard plain.lowercased().hasPrefix("cp"), let first = digits.first, first != "0",
            digits.allSatisfy({ $0.isASCII && $0.isNumber }), let page = Int(digits), page != CodePage.utf8
        else { return nil }
        return page
    }
}

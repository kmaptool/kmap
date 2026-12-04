import Foundation

/// How `rtsa_scale` writes a pass category: 1A to 3B or n/c, in either alphabet and case.
enum PassCategory {
    /// Also `*`, "nc", and a range joined by any dash or a `/`.
    static let pattern: String = {
        let one = "(\(none)|[1-3]\(letters.a)|[1-3]\(letters.b))[*]?"
        return "\(one)([ ]*[-\\u2013\\u2014/][ ]*\(one))?"
    }()

    /// As "Sovy 2 (1B)".
    static let inName =
        ".*(\(letters.none)|[1-3]\(letters.a)|[1-3]\(letters.b)).*"

    private static let none = letters.none.replacingOccurrences(of: "/", with: "/?")

    /// As character classes, since a `|` ends a `subst`.
    private static let letters: (none: String, a: String, b: String) = {
        let both = [StyleWords(cyrillic: false), StyleWords(cyrillic: true)]
        func escaped(_ text: String) -> String {
            text.unicodeScalars.map { $0.isASCII ? String($0) : String(format: "\\u%04X", $0.value) }
                .joined()
        }
        func either(_ key: String) -> String {
            let forms = both.map { Array($0(key)) }
            return forms[0].indices.map { at in
                let chars = forms.map { $0[at] }
                guard chars.contains(where: \.isLetter) else { return String(chars[0]) }
                return "[" + chars.map { escaped($0.uppercased() + $0.lowercased()) }.joined() + "]"
            }.joined()
        }
        return (either("terrain.pass-none"), either("terrain.pass-a"), either("terrain.pass-b"))
    }()

    static func label(_ words: StyleWords) -> String {
        "${rtsa_scale|subst:[ ]*[-\\u2013\\u2014][ ]*~>-|subst:[ ]*/[ ]*~>/"
            + "|subst:\(none)~>\(words("terrain.pass-none"))"
            + "|subst:\(letters.a)~>\(words("terrain.pass-a"))"
            + "|subst:\(letters.b)~>\(words("terrain.pass-b"))}"
    }
}

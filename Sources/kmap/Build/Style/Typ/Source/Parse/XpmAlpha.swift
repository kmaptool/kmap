import Foundation

/// The alpha of a palette entry: 0 opaque, 15 clear.
enum XpmAlpha {
    /// Of the last `<word>alpha=N` after the closing quote, as in mkgmap: any word with this end,
    /// as the `canalalpha` of TYPViewer.
    static func level(in tail: String) -> Int? {
        let tokens = tokens(of: tail)
        var found: Int?
        var at = 0
        while at + 2 < tokens.count {
            guard tokens[at].hasSuffix("alpha"), tokens[at + 1] == "=" else {
                at += 1
                continue
            }
            let number = tokens[at + 2].prefix { $0.isLetter || $0.isNumber }
            found = TypNumber.decoded(String(number)) ?? found
            at += 3
        }
        return found
    }

    /// As in mkgmap: `#RRGGBBAA`, without an alpha of FF, and nil for one of 00. An alpha on `none`
    /// makes it black.
    static func laid(_ alpha: Int?, on colour: String?) -> String? {
        var hex = colour.map { String($0.dropFirst()) } ?? "00000000"
        // Wrapping, as the integers of Java: a damaged file may have any alpha.
        if let alpha { hex = String(hex.prefix(6)) + String(format: "%02X", (255 &- ((alpha &<< 4) &+ alpha)) & 0xFF) }
        guard hex.count == 8 else { return colour }
        switch hex.suffix(2) {
        case "00": return nil
        case "FF": return "#" + hex.prefix(6)
        default: return "#" + hex
        }
    }

    /// Words, with `=` apart, as in the scanner of mkgmap.
    private static func tokens(of tail: String) -> [Substring] {
        tail.split { $0 == " " || $0 == "\t" }.flatMap { word -> [Substring] in
            var out: [Substring] = []
            var rest = word
            while let eq = rest.firstIndex(of: "=") {
                if eq > rest.startIndex { out.append(rest[..<eq]) }
                out.append(rest[eq...eq])
                rest = rest[rest.index(after: eq)...]
            }
            if !rest.isEmpty { out.append(rest) }
            return out
        }
    }
}

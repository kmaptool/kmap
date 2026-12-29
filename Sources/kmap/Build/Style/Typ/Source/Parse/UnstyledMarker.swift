import Foundation

/// `; kmap:unstyled lines 0x01 0x02 - why`: codes left unpainted on purpose.
struct UnstyledMarker {
    private static let prefix = "kmap:unstyled"

    let kind: MapElementKind
    let codes: Set<Int>

    /// Nil for any other comment and for a malformed marker. The text after the codes is a note.
    init?(_ line: String) {
        let body = line.drop { $0 == ";" }.trimmingCharacters(in: .whitespaces)
        guard body.lowercased().hasPrefix(Self.prefix) else { return nil }
        let words = body.dropFirst(Self.prefix.count).split(separator: " ").map(String.init)
        guard let first = words.first?.lowercased(),
            let kind = MapElementKind(rawValue: first.hasSuffix("s") ? String(first.dropLast()) : first)
        else { return nil }
        self.kind = kind
        codes = Set(words.dropFirst().lazy.map(TypNumber.hex).prefix { $0 != nil }.compactMap { $0 })
        if codes.isEmpty { return nil }
    }
}

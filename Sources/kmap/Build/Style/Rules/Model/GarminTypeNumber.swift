import Foundation

enum GarminTypeNumber {
    /// A number as typed: hex with or without `0x`.
    static func parse(_ text: String) -> Int? {
        var t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if t.hasPrefix("0x") { t.removeFirst(2) }
        guard !t.isEmpty, let value = Int(t, radix: 16), value > 0 else { return nil }
        return value
    }

    /// As GType.checkType of mkgmap: another number would stop every later build.
    static func isValid(_ code: Int, for kind: MapElementKind) -> Bool {
        let code = spelled(code, for: kind)
        if (0x10000...0x1ffff).contains(code) { return code & 0xff <= 0x1f }
        switch kind {
        case .line: return (0x01...0x3f).contains(code)
        case .polygon: return (0x01...0x7f).contains(code) && code != 0x4a
        case .point:
            guard (0x0100...0x7fff).contains(code) else { return false }
            let subtype = code & 0xff
            // A city takes no subtype; these 3 ranges may be indexed, which leaves 5 bits.
            if code < 0x1100 { return subtype == 0 }
            if (0x1600..<0x1e00).contains(code) || (0x2a00..<0x3100).contains(code)
                || (0x6400..<0x6700).contains(code)
            {
                return subtype <= 0x1f
            }
            return subtype <= 0x3f
        }
    }

    /// The number as mkgmap reads it: a polygon's 0xYY00 is 0xYY.
    static func spelled(_ code: Int, for kind: MapElementKind) -> Int {
        kind == .polygon && (0x100..<0x10000).contains(code) && code & 0xff == 0 ? code >> 8 : code
    }
}

import Foundation

/// The numbers of a TYP source.
enum TypNumber {
    /// As `Integer.decode` of Java: decimal, hex after `0x`, `0X` or `#`, octal after a leading 0,
    /// with a sign. `Type=47` is 0x2f.
    static func decoded(_ text: String) -> Int? {
        var t = Substring(text.trimmingCharacters(in: .whitespaces))
        var negative = false
        if let sign = t.first, sign == "-" || sign == "+" {
            negative = sign == "-"
            t = t.dropFirst()
        }
        var radix = 10
        if t.hasPrefix("0x") || t.hasPrefix("0X") {
            radix = 16
            t = t.dropFirst(2)
        } else if t.hasPrefix("#") {
            radix = 16
            t = t.dropFirst()
        } else if t.hasPrefix("0"), t.count > 1 {
            radix = 8
            t = t.dropFirst()
        }
        // `Int` would take a 2nd sign.
        guard let first = t.first, first != "-", first != "+", let value = Int(t, radix: radix) else { return nil }
        return negative ? -value : value
    }

    /// With or without `0x`.
    static func hex(_ text: String) -> Int? {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        return Int(t.hasPrefix("0x") ? t.dropFirst(2) : t[...], radix: 16)
    }
}

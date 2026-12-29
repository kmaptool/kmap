import Foundation

/// An opaque colour of 8 bits per channel.
struct RGB: Hashable, Comparable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// `#RRGGBB`, or `#RRGGBBAA` without its alpha, with or without the `#`. Nil for any other
    /// text.
    init?(hex: String) {
        var digits = Substring(hex.trimmingCharacters(in: .whitespaces))
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 6 || digits.count == 8, digits.allSatisfy({ $0.isASCII && $0.isHexDigit }),
            let value = UInt32(digits.prefix(6), radix: 16)
        else { return nil }
        self.init(
            red: UInt8(value >> 16),
            green: UInt8(truncatingIfNeeded: value >> 8),
            blue: UInt8(truncatingIfNeeded: value)
        )
    }

    /// `#RRGGBB`.
    var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }

    static func < (a: RGB, b: RGB) -> Bool { (a.red, a.green, a.blue) < (b.red, b.green, b.blue) }

    /// Squared.
    func distance(to other: RGB) -> Int {
        let r = Int(red) - Int(other.red)
        let g = Int(green) - Int(other.green)
        let b = Int(blue) - Int(other.blue)
        return r * r + g * g + b * b
    }
}

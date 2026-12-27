import Foundation

/// A height of OSM, in the spellings people write: `1527`, `1527,4`, `1 527`, `1,527`, `1527 m`,
/// `5000 ft`, `5000'`.
struct WrittenHeight {
    private static let metresPerFoot = 0.3048
    private static let feetSuffixes = ["feet", "ft", "'", "\u{2032}"]
    private static let metreSuffixes = ["metres", "meters", "m", "\u{43C}"]

    let value: Double
    let isInFeet: Bool

    /// Nil for what is no height.
    init?(_ written: String) {
        // Most are a number alone.
        if written.utf8.allSatisfy(Self.isOfNumber), let value = Double(written) {
            self.value = value
            isInFeet = false
            return
        }
        // By scalar: a zero-width space is no whitespace as a character.
        var text = String(
            written.lowercased().unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }
        )
        let feet = Self.feetSuffixes.first(where: text.hasSuffix)
        if let suffix = feet ?? Self.metreSuffixes.first(where: text.hasSuffix) { text.removeLast(suffix.count) }
        // `Double` reads `0x10` and `1e3` too.
        guard text.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) || ",.+-".unicodeScalars.contains($0) })
        else { return nil }
        guard let value = Double(Self.withDecimalPoint(text)) else { return nil }
        self.value = value
        isInFeet = feet != nil
    }

    var metres: Double { isInFeet ? metresFromFeet : value }

    /// Whatever the unit written.
    var metresFromFeet: Double { value * Self.metresPerFoot }

    private static func isOfNumber(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) || byte == UInt8(ascii: ".")
    }

    /// `1,527` and `1,527.4` have groups of thousands, `1527,4` a decimal comma. Of both signs the
    /// last one is the decimal.
    private static func withDecimalPoint(_ text: String) -> String {
        guard let comma = text.lastIndex(of: ",") else { return text }
        if let point = text.lastIndex(of: "."), point < comma {
            return text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        }
        let hasGroups = text.contains(".") || groupsThousands(text)
        return text.replacingOccurrences(of: ",", with: hasGroups ? "" : ".")
    }

    /// Whether every comma has 3 digits after it, as in `14,505` and not in `1,5` or `0,500`.
    private static func groupsThousands(_ text: String) -> Bool {
        let groups = text.trimmingPrefix(while: { "+-".contains($0) })
            .split(separator: ",", omittingEmptySubsequences: false)
        guard groups.count > 1, let first = groups.first, (1...3).contains(first.count), first.first != "0",
            first.allSatisfy(\.isNumber)
        else { return false }
        return groups.dropFirst().allSatisfy { $0.count == 3 && $0.allSatisfy(\.isNumber) }
    }
}

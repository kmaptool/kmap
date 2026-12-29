import Foundation

/// Writes text in a code page.
enum CodePageEncoder {
    private static let question: UInt8 = 0x3F

    /// The bytes by their characters, for each page used.
    private static let known = Locked<[Int: [UInt32: UInt8]]>([:])

    /// - Parameter lossy: writes `?` for a character not in the page.
    /// - Returns: nil where a character is not in the page, unless `lossy`.
    static func encode(_ text: String, codePage: Int, lossy: Bool = false) -> [UInt8]? {
        // ASCII is the lower half of each page.
        if codePage == CodePage.utf8 || text.utf8.allSatisfy({ $0 < 0x80 }) { return Array(text.utf8) }
        guard let table = bytes(of: codePage) else {
            // Latin-1 is the first 256 scalars.
            return write(text, lossy: lossy) { $0 < 0x100 ? UInt8($0) : nil }
        }
        // These pages have only precomposed characters, so the text is composed first. Nothing
        // below U+0300, the first combining mark, changes.
        let isComposed = text.unicodeScalars.allSatisfy { $0.value < 0x300 }
        let composed = isComposed ? text : text.precomposedStringWithCanonicalMapping
        return write(composed, lossy: lossy) { $0 < 0x80 ? UInt8($0) : table[$0] }
    }

    private static func write(_ text: String, lossy: Bool, _ byte: (UInt32) -> UInt8?) -> [UInt8]? {
        var out = [UInt8]()
        out.reserveCapacity(text.unicodeScalars.count)
        for scalar in text.unicodeScalars {
            guard let found = byte(scalar.value) ?? (lossy ? question : nil) else { return nil }
            out.append(found)
        }
        return out
    }

    private static func bytes(of codePage: Int) -> [UInt32: UInt8]? {
        guard let table = CodePageTables.all[codePage] else { return nil }
        return known.withLock { known in
            if let hit = known[codePage] { return hit }
            var map = [UInt32: UInt8](minimumCapacity: 128)
            for (offset, scalar) in table.enumerated() where scalar != CodePageTables.undefined {
                map[UInt32(scalar)] = UInt8(0x80 + offset)
            }
            known[codePage] = map
            return map
        }
    }
}

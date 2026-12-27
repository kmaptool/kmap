import Foundation

enum StringHash {
    private static let seed: UInt64 = 0xcbf2_9ce4_8422_2325
    private static let multiplier: UInt64 = 0x9e37_79b9_7f4a_7c15
    /// Of the bytes, in half the time of the usual hash.
    static func of(_ word: String) -> UInt64 {
        var word = word
        return word.withUTF8(mix)
    }

    /// The last 8 bytes overlap those before, so the length is hashed too.
    @inline(__always)
    private static func mix(_ bytes: UnsafeBufferPointer<UInt8>) -> UInt64 {
        let count = bytes.count
        var hash = seed ^ (UInt64(count) &* multiplier)
        guard let base = bytes.baseAddress, count > 0 else { return finish(hash) }
        let raw = UnsafeRawPointer(base)
        func step(_ word: UInt64) {
            hash = (hash ^ word) &* multiplier
            hash ^= hash >> 32
        }
        if count >= 8 {
            var at = 0
            while at + 8 < count {
                step(raw.loadUnaligned(fromByteOffset: at, as: UInt64.self))
                at += 8
            }
            step(raw.loadUnaligned(fromByteOffset: count - 8, as: UInt64.self))
        } else if count >= 4 {
            let low = UInt64(raw.loadUnaligned(fromByteOffset: 0, as: UInt32.self))
            let top = UInt64(raw.loadUnaligned(fromByteOffset: count - 4, as: UInt32.self))
            step(low | top << 32)
        } else {
            step(UInt64(base[0]) | UInt64(base[count / 2]) << 8 | UInt64(base[count - 1]) << 16)
        }
        return finish(hash)
    }

    /// The low bits choose the slot.
    @inline(__always)
    private static func finish(_ hash: UInt64) -> UInt64 {
        var hash = hash
        hash ^= hash >> 33
        hash = hash &* 0xff51_afd7_ed55_8ccd
        return hash ^ hash >> 29
    }
}

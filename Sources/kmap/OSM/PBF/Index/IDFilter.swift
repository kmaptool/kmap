import Foundation

/// A Bloom filter. True is wrong for 1 in 72 to 1 in 270 of the ids outside the set, false is
/// always right.
struct IDFilter {
    /// Before the size is rounded up to a power of 2.
    private static let bitsPerID = 16
    private static let leastBits: UInt64 = 512

    private var words: [UInt64] = []
    private var mask: UInt64 = 0

    init(_ ids: some Collection<Int64>) {
        guard !ids.isEmpty else { return }
        var bits = Self.leastBits
        while bits < UInt64(ids.count * Self.bitsPerID) { bits <<= 1 }
        mask = bits - 1
        words = [UInt64](repeating: 0, count: Int(bits) / 64)
        for id in ids {
            let (a, b) = Self.probes(id, mask: mask)
            words[Int(a >> 6)] |= 1 << (a & 63)
            words[Int(b >> 6)] |= 1 << (b & 63)
        }
    }

    @inline(__always)
    func mayContain(_ id: Int64) -> Bool {
        guard !words.isEmpty else { return false }
        let (a, b) = Self.probes(id, mask: mask)
        return words.withUnsafeBufferPointer { bits in
            bits[Int(a >> 6)] >> (a & 63) & 1 == 1 && bits[Int(b >> 6)] >> (b & 63) & 1 == 1
        }
    }

    /// The ids come in long runs, whose low bits alone would fill a few words.
    @inline(__always)
    private static func probes(_ id: Int64, mask: UInt64) -> (UInt64, UInt64) {
        var h = UInt64(bitPattern: id) &+ 0x9E37_79B9_7F4A_7C15
        h = (h ^ (h >> 30)) &* 0xBF58_476D_1CE4_E5B9
        h = (h ^ (h >> 27)) &* 0x94D0_49BB_1331_11EB
        h = h ^ (h >> 31)
        return (h & mask, (h >> 32 | h << 32) & mask)
    }
}

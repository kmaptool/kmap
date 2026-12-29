/// The 64-bit FNV-1a hash with a multiplier of kmap, 2^44 + 0x1b3 in place of 2^40 + 0x1b3. The
/// values are kept in files, so it must not change. Not for security.
enum FNV1a {
    static func hash(_ bytes: some Sequence<UInt8>) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in bytes { hash = (hash ^ UInt64(byte)) &* 0x1000_0000_01B3 }
        return hash
    }
}

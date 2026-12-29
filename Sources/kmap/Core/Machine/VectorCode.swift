import CVector

/// The vector instructions in use on this processor, for `kmap doctor`.
enum VectorCode {
    static var name: String { name(ofTier: Int(kmap_vector_tier())) }

    /// - Parameter tier: as `kmap_vector_tier` returns it.
    static func name(ofTier tier: Int) -> String {
        switch tier {
        case 1:
            #if arch(arm64)
            return "NEON"
            #else
            return "SSE2"
            #endif
        case 2: return "SSSE3"
        case 3: return "SSE4.1"
        case 4: return "AVX2"
        default: return "none"
        }
    }
}

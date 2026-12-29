import Foundation

/// A TYP taken into the library.
struct ImportedTyp {
    let url: URL
    /// Whether the TYP was compiled.
    var decompiled = false
    var elements = 0
    /// Elements read inexactly.
    var refused = 0
    /// The kept copy of a compiled one.
    var original: URL?
    /// See `TypFingerprint`.
    let fingerprint: UInt64
}

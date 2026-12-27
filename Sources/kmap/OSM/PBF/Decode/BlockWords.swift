import Foundation

/// The strings of a block that are known words, found once for all its objects.
struct BlockWords<Kind: Equatable & Sendable> {
    /// By the index of the string.
    private let kinds: [Kind?]

    /// Of no block.
    init() { kinds = [] }

    init(_ known: KnownWords<Kind>, in strings: StringPool) {
        kinds = (0..<strings.count).map { strings.bytes($0).flatMap(known.kind) }
    }

    /// Nil for any other string. A damaged file may have an index outside the strings.
    @inline(__always)
    subscript(index: Int32) -> Kind? {
        index >= 0 && Int(index) < kinds.count ? kinds[Int(index)] : nil
    }

    func contains(_ kind: Kind) -> Bool { kinds.contains(kind) }
}

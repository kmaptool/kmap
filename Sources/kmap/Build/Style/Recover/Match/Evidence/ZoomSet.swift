/// Zooms or levels of a map, by their resolution. Held for each object seen, so 1 number.
struct ZoomSet: Sequence, Hashable, Sendable {
    private var bits: UInt32 = 0

    init(_ zooms: some Sequence<Int> = []) { zooms.forEach { insert($0) } }

    var isEmpty: Bool { bits == 0 }
    var coarsest: Int? { isEmpty ? nil : bits.trailingZeroBitCount }
    var finest: Int? { isEmpty ? nil : UInt32.bitWidth - 1 - bits.leadingZeroBitCount }

    mutating func insert(_ zoom: Int) { bits |= 1 << zoom }

    mutating func formUnion(_ other: ZoomSet) { bits |= other.bits }

    func contains(_ zoom: Int) -> Bool { bits & 1 << zoom != 0 }

    /// The next finer one.
    func next(after zoom: Int) -> Int? {
        let finer = bits >> (zoom + 1)
        return finer == 0 ? nil : zoom + 1 + finer.trailingZeroBitCount
    }

    func makeIterator() -> AnyIterator<Int> {
        var left = bits
        return AnyIterator {
            guard left != 0 else { return nil }
            defer { left &= left - 1 }
            return left.trailingZeroBitCount
        }
    }
}

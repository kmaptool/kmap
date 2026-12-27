/// The ways that have each gram, by its hash. A table of the leading bits, about 1 entry a gram,
/// tells where to look.
struct GramIndex: Sendable {
    /// A gram that more ways share is an artefact of the grid.
    static let tooCommon = 16

    /// Sorted by gram.
    private let pairs: [(gram: UInt64, slot: Int32)]
    private let starts: [Int32]
    private let shift: Int

    init(_ pairs: [(gram: UInt64, slot: Int32)] = []) {
        let bits = max(1, Int.bitWidth - pairs.count.leadingZeroBitCount), shift = UInt64.bitWidth - bits
        var starts = [Int32](repeating: 0, count: (1 << bits) + 1)
        for pair in pairs { starts[Int(pair.gram >> shift) + 1] += 1 }
        for at in 1..<starts.count { starts[at] += starts[at - 1] }
        self.pairs = pairs.sorted { $0.gram < $1.gram }
        self.starts = starts
        self.shift = shift
    }

    /// Counts for each way how many of the grams it has.
    func vote(_ grams: [UInt64], into votes: inout [Int32: Int]) {
        // Borrowed for all of them: a slice per gram makes the threads wait for each other.
        pairs.withUnsafeBufferPointer { pairs in
            starts.withUnsafeBufferPointer { starts in
                for gram in grams {
                    let bucket = Int(gram >> shift)
                    let like = Self.places(of: gram, in: pairs, Int(starts[bucket])..<Int(starts[bucket + 1]))
                    guard like.count <= Self.tooCommon else { continue }
                    for at in like { votes[pairs[at].slot, default: 0] += 1 }
                }
            }
        }
    }

    private static func places(
        of gram: UInt64,
        in pairs: UnsafeBufferPointer<(gram: UInt64, slot: Int32)>,
        _ bucket: Range<Int>
    ) -> Range<Int> {
        var from = bucket.lowerBound
        while from < bucket.upperBound, pairs[from].gram < gram { from += 1 }
        var end = from
        while end < bucket.upperBound, pairs[end].gram == gram { end += 1 }
        return from..<end
    }
}

/// The unit of matching: hashes of consecutive grid cells.
enum CellGram {
    /// FNV-1a over 3 consecutive cells: 1 vertex is shared by many ways, 3 name a stretch of 1.
    /// Collisions are cheap, as a match needs a run of grams.
    static func gram(_ a: UInt64, _ b: UInt64, _ c: UInt64) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for v in [a, b, c] {
            h ^= v
            h = h &* 0x100000001b3
        }
        return h
    }

    /// The single edge of a 2-vertex way, hashed apart from the triples.
    static func edge(_ a: UInt64, _ b: UInt64) -> UInt64 { gram(a, b, .max) }

    static func grams<Chain: RandomAccessCollection>(of cells: Chain) -> [UInt64]
    where Chain.Element == UInt64, Chain.Index == Int {
        guard cells.count >= 3 else { return [] }
        var out: [UInt64] = []
        out.reserveCapacity(cells.count - 2)
        let base = cells.startIndex
        for i in 0..<(cells.count - 2) {
            out.append(gram(cells[base + i], cells[base + i + 1], cells[base + i + 2]))
        }
        return out
    }

    static func gramsReversed<Chain: RandomAccessCollection>(of cells: Chain) -> [UInt64]
    where Chain.Element == UInt64, Chain.Index == Int {
        guard cells.count >= 3 else { return [] }
        var out: [UInt64] = []
        out.reserveCapacity(cells.count - 2)
        let last = cells.startIndex + cells.count - 1
        for i in 0..<(cells.count - 2) {
            out.append(gram(cells[last - i], cells[last - i - 1], cells[last - i - 2]))
        }
        return out
    }
}

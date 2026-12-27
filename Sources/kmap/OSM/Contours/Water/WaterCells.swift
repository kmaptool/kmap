import Foundation

/// Rows of cells of half an arc-second, 15 m, finer than any elevation. A degree has 1 row and 1
/// column of the next ones too: the tracer has nodes on its north and east edge, and they are to
/// read as in the neighbour.
struct WaterCells {
    static let perDegree = 7200
    static let side = perDegree + 1

    private static let bitsPerWord = 64
    private static let wordsPerRow = (side + bitsPerWord - 1) / bitsPerWord

    /// The numbers of the first row and column, from latitude and longitude 0: a cell on a seam
    /// has the same number in both degrees, and so the same centre.
    private let south: Int, west: Int
    /// Of the degree.
    private let rows: Range<Int>
    private var words: [UInt64]

    /// For the whole degree.
    init(lat: Int, lon: Int) {
        self.init(south: lat * Self.perDegree, west: lon * Self.perDegree, rows: 0..<Self.side)
    }

    private init(south: Int, west: Int, rows: Range<Int>) {
        self.south = south
        self.west = west
        self.rows = rows
        words = [UInt64](repeating: 0, count: rows.count * Self.wordsPerRow)
    }

    /// Dry cells of the rows that the rings are in.
    func layer(under rings: [WaterRing]) -> WaterCells {
        let spans = rings.compactMap(span)
        let first = spans.map(\.lowerBound).min() ?? 0, last = spans.map(\.upperBound).max() ?? 0
        return WaterCells(south: south, west: west, rows: first..<last)
    }

    /// False outside.
    func isWet(lat: Double, lon: Double) -> Bool {
        let row = Self.number(lat) - south, column = Self.number(lon) - west
        guard rows.contains(row), (0..<Self.side).contains(column) else { return false }
        let word = (row - rows.lowerBound) * Self.wordsPerRow + column / Self.bitsPerWord
        return words[word] & (1 << UInt64(column % Self.bitsPerWord)) != 0
    }

    /// Adds the wet cells of a layer.
    mutating func formUnion(_ layer: WaterCells) {
        let start = (layer.rows.lowerBound - rows.lowerBound) * Self.wordsPerRow
        for i in layer.words.indices { words[start + i] |= layer.words[i] }
    }

    /// By scanlines through the centres of the rows, even-odd.
    mutating func fill(_ ring: WaterRing, wet: Bool) {
        guard let span = span(of: ring)?.clamped(to: rows), !span.isEmpty else { return }
        let n = ring.count, scale = Double(Self.perDegree)
        // The edges by the first row they may cross, 1 more at each end. A coast has 100000 points,
        // and most are far from a row.
        var startsAt = [[Int]](repeating: [], count: span.count)
        var endsAfter = [Int](repeating: 0, count: n)
        for i in 0..<n {
            let j = i == 0 ? n - 1 : i - 1
            let lo = min(ring.lat(i), ring.lat(j)), hi = max(ring.lat(i), ring.lat(j))
            let from = max(span.lowerBound, Self.number(lo) - south - 1)
            let upTo = min(span.upperBound - 1, Self.number(hi) - south + 1)
            guard from <= upTo else { continue }
            startsAt[from - span.lowerBound].append(i)
            endsAfter[i] = upTo
        }
        var active: [Int] = []
        var crossings: [Double] = []
        for row in span {
            let y = (Double(south + row) + 0.5) / scale
            active.append(contentsOf: startsAt[row - span.lowerBound])
            active.removeAll { endsAfter[$0] < row }
            crossings.removeAll(keepingCapacity: true)
            for i in active {
                let j = i == 0 ? n - 1 : i - 1
                let yi = ring.lat(i), yj = ring.lat(j)
                if (yi > y) != (yj > y) {
                    crossings.append((ring.lon(j) - ring.lon(i)) * (y - yi) / (yj - yi) + ring.lon(i))
                }
            }
            guard crossings.count >= 2 else { continue }
            crossings.sort()
            var at = 0
            while at + 1 < crossings.count {
                // Those with their centres between the crossings.
                let from = max(0, Int((crossings[at] * scale - 0.5).rounded(.up)) - west)
                let upTo = min(Self.side - 1, Int((crossings[at + 1] * scale - 0.5).rounded(.down)) - west)
                if from <= upTo { set(row: row, from...upTo, wet: wet) }
                at += 2
            }
        }
    }

    /// The rows of the degree that a ring is in. Nil for a ring beside it.
    private func span(of ring: WaterRing) -> Range<Int>? {
        var low = Double.infinity, high = -Double.infinity
        for i in 0..<ring.count { low = min(low, ring.lat(i)); high = max(high, ring.lat(i)) }
        guard low <= high else { return nil }
        let first = max(0, Self.number(low) - south), last = min(Self.side - 1, Self.number(high) - south)
        return first <= last ? first..<last + 1 : nil
    }

    private mutating func set(row: Int, _ columns: ClosedRange<Int>, wet: Bool) {
        let start = (row - rows.lowerBound) * Self.wordsPerRow
        let first = columns.lowerBound / Self.bitsPerWord, last = columns.upperBound / Self.bitsPerWord
        for word in first...last {
            var mask = UInt64.max
            if word == first { mask &= .max << UInt64(columns.lowerBound % Self.bitsPerWord) }
            if word == last { mask &= .max >> UInt64(Self.bitsPerWord - 1 - columns.upperBound % Self.bitsPerWord) }
            if wet { words[start + word] |= mask } else { words[start + word] &= ~mask }
        }
    }

    /// Of the row of a latitude, or the column of a longitude, from 0.
    private static func number(_ degrees: Double) -> Int { Int((degrees * Double(perDegree)).rounded(.down)) }
}

import Foundation

/// The edges of the cells of a grid. Each has a number, so a crossing in 2 cells is known by a
/// whole number and not by its coordinates.
struct ContourEdges {
    /// East and south from the corner. The other 2 are of the neighbours.
    private static let perCell = 2

    /// Samples a side of the grid.
    let n: Int

    /// Whether the numbers of a grid fit.
    static func hold(_ n: Int) -> Bool { n * n * perCell - 1 <= Int(Int32.max) }

    func key(_ row: Int, _ column: Int, south: Bool) -> Int32 {
        Int32((row * n + column) * Self.perCell + (south ? 1 : 0))
    }

    /// The place `along` the edge, from 0 to 1.
    func place(_ key: Int32, _ along: Double, in grid: ContourGrid) -> (lat: Double, lon: Double) {
        let isSouth = key & 1 == 1
        let cell = Int(key >> 1)
        let row = cell / n, column = cell % n
        return isSouth
            ? (grid.latitude(Double(row) + along), grid.longitude(Double(column)))
            : (grid.latitude(Double(row)), grid.longitude(Double(column) + along))
    }

    /// The crossings by the edge of each, and by number on 1 edge. A radix sort, 11 bits a pass:
    /// the keys are small whole numbers, and each pass keeps the order of the one before.
    static func order(_ edge: [Int32]) -> [Int32] {
        let count = edge.count
        var order = [Int32](unsafeUninitializedCapacity: count) { ids, filled in
            for id in 0..<count { ids[id] = Int32(id) }
            filled = count
        }
        guard count > 1 else { return order }
        let digitBits = 11, buckets = 1 << digitBits
        var scratch = [Int32](repeating: 0, count: count)
        var starts = [Int](repeating: 0, count: buckets)
        edge.withUnsafeBufferPointer { edge in
            var highest: UInt32 = 0
            for key in edge { highest = max(highest, UInt32(bitPattern: key)) }
            let passes = max(1, (UInt32.bitWidth - highest.leadingZeroBitCount + digitBits - 1) / digitBits)
            for pass in 0..<passes {
                let shift = UInt32(pass * digitBits), mask = UInt32(buckets - 1)
                order.withUnsafeBufferPointer { from in
                    scratch.withUnsafeMutableBufferPointer { to in
                        starts.withUnsafeMutableBufferPointer { starts in
                            starts.update(repeating: 0)
                            for id in from {
                                starts[Int(UInt32(bitPattern: edge[Int(id)]) >> shift & mask)] += 1
                            }
                            var at = 0
                            for bucket in 0..<buckets {
                                let held = starts[bucket]
                                starts[bucket] = at
                                at += held
                            }
                            for id in from {
                                let bucket = Int(UInt32(bitPattern: edge[Int(id)]) >> shift & mask)
                                to[starts[bucket]] = id
                                starts[bucket] += 1
                            }
                        }
                    }
                }
                swap(&order, &scratch)
            }
        }
        return order
    }
}

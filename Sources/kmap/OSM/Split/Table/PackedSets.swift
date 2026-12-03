import Foundation

/// Sets of tiles end to end: workers would contend for the count of an array to a set.
struct PackedSets {
    private(set) var tiles: [UInt16] = []
    private var starts: [Int32] = [0]

    @inline(__always)
    func range(of number: Int) -> Range<Int> {
        Int(starts[number])..<Int(starts[number + 1])
    }

    subscript(number: Int) -> ArraySlice<UInt16> { tiles[range(of: number)] }

    mutating func append(_ set: [UInt16]) {
        tiles.append(contentsOf: set)
        starts.append(Int32(tiles.count))
    }
}

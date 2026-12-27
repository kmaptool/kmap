import Foundation

/// The crossings of 1 level with the edges of the grid, and which are joined. They are numbered as
/// met.
struct ContourLevel {
    /// How far along its edge a crossing is, from 0 to 1.
    private(set) var along: [Double] = []
    /// The key of the edge in `ContourEdges`.
    private(set) var edge: [Int32] = []
    /// The 2 neighbours of a crossing in its line, or -1: an edge is in 2 cells at most, and a cell
    /// joins a crossing once.
    private(set) var linkA: [Int32] = []
    private(set) var linkB: [Int32] = []
    /// The crossing of the last row on each column, and that row: the cells with an edge in common
    /// are near in the sweep, so a table of 1 row is enough and is not cleared.
    private var eastID: [Int32]
    private var eastRow: [Int32]
    private var southID: [Int32]
    private var southRow: [Int32]

    init(width: Int) {
        eastID = [Int32](repeating: -1, count: width)
        eastRow = [Int32](repeating: -1, count: width)
        southID = [Int32](repeating: -1, count: width)
        southRow = [Int32](repeating: -1, count: width)
    }

    /// The number of the crossing, new for the first cell to reach the edge.
    mutating func east(row: Int32, column: Int, key: Int32, at position: Double) -> Int32 {
        if eastRow[column] == row { return eastID[column] }
        let made = make(key, position)
        eastRow[column] = row
        eastID[column] = made
        return made
    }

    mutating func south(row: Int32, column: Int, key: Int32, at position: Double) -> Int32 {
        if southRow[column] == row { return southID[column] }
        let made = make(key, position)
        southRow[column] = row
        southID[column] = made
        return made
    }

    mutating func join(_ first: Int32, _ second: Int32) {
        assert(linkB[Int(first)] < 0 && linkB[Int(second)] < 0, "a crossing joined 3 ways")
        if linkA[Int(first)] < 0 { linkA[Int(first)] = second } else { linkB[Int(first)] = second }
        if linkA[Int(second)] < 0 { linkA[Int(second)] = first } else { linkB[Int(second)] = first }
    }

    /// The first neighbour left, taken out of both. Nil at a loose end.
    mutating func takeNext(of crossing: Int32) -> Int32? {
        let first = linkA[Int(crossing)]
        let next = first >= 0 ? first : linkB[Int(crossing)]
        guard next >= 0 else { return nil }
        unlink(crossing, next)
        unlink(next, crossing)
        return next
    }

    func links(of crossing: Int32) -> Int {
        (linkA[Int(crossing)] >= 0 ? 1 : 0) + (linkB[Int(crossing)] >= 0 ? 1 : 0)
    }

    /// The tables of the sweep, of no use after it.
    mutating func dropSweep() {
        eastID = []; eastRow = []
        southID = []; southRow = []
    }

    private mutating func make(_ key: Int32, _ position: Double) -> Int32 {
        let made = Int32(along.count)
        along.append(position)
        edge.append(key)
        linkA.append(-1)
        linkB.append(-1)
        return made
    }

    private mutating func unlink(_ from: Int32, _ what: Int32) {
        if linkA[Int(from)] == what {
            linkA[Int(from)] = -1
        } else if linkB[Int(from)] == what {
            linkB[Int(from)] = -1
        }
    }
}

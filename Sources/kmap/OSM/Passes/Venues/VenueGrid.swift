import Foundation

/// The areas of 1 tag, filed by the ground they cover.
///
/// They run from a shed to a national park, so there is a grid per size, each of double the cells
/// of the one before. An area is in the grid where it spans no more than 2 cells each way, and a
/// point is looked for in each. The cells are sorted keys: most of the ground is empty.
struct VenueGrid {
    private struct Level {
        /// In order.
        var keys: [Int64] = []
        /// Cell `i` has the areas `items[starts[i]..<starts[i + 1]]`.
        var starts: [Int32] = []
        var items: [Int32] = []
    }

    /// A grid for fewer areas costs more than it saves.
    static let leastWorthIndexing = 64
    /// 16 million times the smallest area.
    private static let mostLevels = 24

    private var x0 = 0.0, y0 = 0.0
    /// The side of a cell of the first grid.
    private var base = 0.0
    private var levels: [Level] = []
    /// The number of the areas without a grid: each may cover any point.
    private var unfiled = 0

    init(_ areas: [VenueArea]) {
        guard areas.count >= Self.leastWorthIndexing else {
            unfiled = areas.count
            return
        }
        var x1 = -Double.infinity, y1 = -Double.infinity, smallest = Double.infinity
        x0 = .infinity; y0 = .infinity
        for area in areas {
            x0 = min(x0, area.box.x0); y0 = min(y0, area.box.y0)
            x1 = max(x1, area.box.x1); y1 = max(y1, area.box.y1)
            // A ring folded onto a point has none, and no cell is as small.
            if area.extent > 0 { smallest = min(smallest, area.extent) }
        }
        let span = max(x1 - x0, y1 - y0)
        guard span > 0, span.isFinite else {
            unfiled = areas.count
            return
        }
        base = max(min(smallest, span), span / Double(1 << Self.mostLevels))
        let count = min(Self.mostLevels, max(1, Int(log2(span / base).rounded(.up)) + 1))
        var filed = [[(key: Int64, index: Int32)]](repeating: [], count: count)
        for (index, area) in areas.enumerated() {
            let level = min(count - 1, max(0, Int(log2(max(area.extent, base) / base).rounded(.up))))
            let side = side(of: level)
            for row in cell(area.box.y0 - y0, side)...cell(area.box.y1 - y0, side) {
                for column in cell(area.box.x0 - x0, side)...cell(area.box.x1 - x0, side) {
                    filed[level].append((Self.key(row, column), Int32(index)))
                }
            }
        }
        levels = filed.map(Self.level)
    }

    /// The indices of the areas that may cover a point, in no order.
    func candidates(at point: (x: Double, y: Double), _ body: (Int) -> Void) {
        for index in 0..<unfiled { body(index) }
        for (number, level) in levels.enumerated() {
            let side = side(of: number)
            let key = Self.key(cell(point.y - y0, side), cell(point.x - x0, side))
            var low = 0, high = level.keys.count
            while low < high {
                let mid = (low + high) / 2
                if level.keys[mid] < key { low = mid + 1 } else { high = mid }
            }
            guard low < level.keys.count, level.keys[low] == key else { continue }
            for at in Int(level.starts[low])..<Int(level.starts[low + 1]) { body(Int(level.items[at])) }
        }
    }

    private static func key(_ row: Int64, _ column: Int64) -> Int64 {
        row << Int64(UInt32.bitWidth) | (column & Int64(UInt32.max))
    }

    private static func level(_ filed: [(key: Int64, index: Int32)]) -> Level {
        var level = Level()
        level.items.reserveCapacity(filed.count)
        for entry in filed.sorted(by: { $0.key == $1.key ? $0.index < $1.index : $0.key < $1.key }) {
            if level.keys.last != entry.key {
                level.keys.append(entry.key)
                level.starts.append(Int32(level.items.count))
            }
            level.items.append(entry.index)
        }
        level.starts.append(Int32(level.items.count))
        return level
    }

    private func side(of level: Int) -> Double { base * Double(1 << level) }

    private func cell(_ distance: Double, _ side: Double) -> Int64 { Int64((distance / side).rounded(.down)) }
}

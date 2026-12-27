import Foundation

/// The samples of a tile, as in the file. The nodes are numbered by rows from the north-west
/// corner.
struct HGTTile {
    let grid: HGTGrid
    private(set) var bytes: [UInt8]

    init(_ grid: HGTGrid) {
        self.grid = grid
        bytes = [UInt8](repeating: 0, count: grid.bytes)
    }

    /// Nil unless the file is a tile of that grid.
    init?(_ file: URL, _ grid: HGTGrid) {
        guard let data = try? Data(contentsOf: file), data.count == grid.bytes else { return nil }
        self.grid = grid
        bytes = [UInt8](data)
    }

    /// The sample `line` of `lines` steps from one to the other.
    static func slope(from far: UInt16, to near: UInt16, line: Int, of lines: Int) -> UInt16 {
        let far = metres(far), near = metres(near)
        let height = far + (near - far) * Double(line) / Double(lines)
        return UInt16(bitPattern: (HGTHeights.metres(height) ?? 0).bigEndian)
    }

    func sample(_ node: Int) -> UInt16 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: node * 2, as: UInt16.self) }
    }

    /// The sample for node `i` of a line at an edge, on the slope from the edge to the line that is
    /// `lines` lines inwards.
    func slope(_ edge: HGTEdge, _ i: Int, line: Int, of lines: Int) -> UInt16 {
        Self.slope(
            from: sample(edge.node(i, grid, inwards: 0)),
            to: sample(edge.node(i, grid, inwards: lines)),
            line: line,
            of: lines
        )
    }

    mutating func set(_ node: Int, _ sample: UInt16) {
        bytes.withUnsafeMutableBytes { $0.storeBytes(of: sample, toByteOffset: node * 2, as: UInt16.self) }
    }

    /// Returns how many of the heights are finite. The others are 0.
    mutating func set(row: Int, _ heights: UnsafePointer<Double>) -> Int {
        bytes.withUnsafeMutableBufferPointer { bytes in
            bytes.baseAddress.map { HGTHeights.store(heights, count: grid.side, into: $0 + row * grid.side * 2) } ?? 0
        }
    }

    private static func metres(_ sample: UInt16) -> Double { Double(Int16(bigEndian: Int16(bitPattern: sample))) }
}

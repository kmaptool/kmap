import Foundation

/// Nodes of a tile on the disk, by their numbers. The samples are as in the file.
enum HGTNodes {
    /// Nil unless the file is a tile of that grid. The file is closed again: Windows does not
    /// replace one that is mapped.
    static func read(_ nodes: [Int], of file: URL, _ grid: HGTGrid) -> [UInt16]? {
        guard grid.isWhole(file),
            let data = try? Data(contentsOf: file, options: .alwaysMapped), data.count == grid.bytes
        else { return nil }
        return data.withUnsafeBytes { tile in
            nodes.map { tile.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self) }
        }
    }
}

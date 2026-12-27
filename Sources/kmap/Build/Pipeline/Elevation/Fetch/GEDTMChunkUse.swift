import Foundation

/// Removes each chunk once no cell needs it, so that a build stopped later leaves only those it
/// would read again.
final class GEDTMChunkUse: Sendable {
    private let files: [Int: URL]
    /// The cells left to convert, by tile.
    private let left: Locked<[Int: Int]>

    init(_ needs: [GEDTMCellNeed], files: [Int: URL]) {
        self.files = files
        left = Locked(needs.flatMap(\.tiles).reduce(into: [:]) { $0[$1, default: 0] += 1 })
    }

    /// One that failed keeps its chunks.
    func converted(_ need: GEDTMCellNeed) {
        let free = left.withLock { left in
            need.tiles.filter { tile in
                left[tile, default: 0] -= 1
                return left[tile] == 0
            }
        }
        for tile in free { files[tile].map(FileTools.removeIfPresent) }
    }
}

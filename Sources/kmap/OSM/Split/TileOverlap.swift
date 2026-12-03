import Foundation

/// How far past its frame a tile may paint, in map units.
enum TileOverlap {
    /// About 4.8 km. Must be the same for the split and the compiler.
    static let shape: Int32 = 2048
    /// About 600 m: none leaves a hairline at the frame, more covers the neighbour.
    static let land: Int32 = 640
}

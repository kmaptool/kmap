import Foundation

/// The ids of the nodes and links the repair adds: above those of OSM, below those of the contours.
enum InventedIDs {
    private static let first: Int64 = 1 << 40
    private static let count: Int64 = 1 << 32

    /// The regions of a build are merged into 1 stream, so each has ids of its own.
    static func slice(ofRegion index: Int) -> Range<Int64> {
        let start = first + Int64(index) * count
        return start..<(start + count)
    }
}

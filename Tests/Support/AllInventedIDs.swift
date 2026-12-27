@testable import kmap

extension InventedIDs {
    /// Of any region.
    static let all = slice(ofRegion: 0).lowerBound..<ContourOutput.nodeIDBase
}

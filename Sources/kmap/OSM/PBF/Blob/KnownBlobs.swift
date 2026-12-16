import Foundation

struct KnownBlobs {
    let lengths: [Int]
    let parts: [OSMParts]

    /// False for a file rewritten within 1 tick of a coarse clock, unless its blobs are as long.
    func describes(_ blobs: [UnsafeRawBufferPointer]) -> Bool {
        lengths.count == blobs.count && zip(lengths, blobs).allSatisfy { $0 == $1.count }
    }
}

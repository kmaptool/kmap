import Foundation

protocol ElementBlock: ~Copyable {
    associatedtype Run: ElementRun

    init(count: Int)

    var isEmpty: Bool { get }
    var isFull: Bool { get }

    /// Returns the index after the last element taken, short of the range where the block is full.
    mutating func add(_ run: Run, _ range: Range<Int>, _ words: inout RunWords) -> Int
    borrowing func blob() -> BlobPiece
}

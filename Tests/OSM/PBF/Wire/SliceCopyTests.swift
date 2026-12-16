import XCTest

@testable import kmap

/// `Array(slice)` of a whole buffer shares it, with its spare capacity.
final class SliceCopyTests: XCTestCase {
    /// As in the reader: 1 array, emptied for each object.
    private func scratch(longest: Int, then short: Int) -> ArraySlice<Int64> {
        var buffer: [Int64] = []
        buffer.append(contentsOf: (0..<longest).map(Int64.init))
        buffer.removeAll(keepingCapacity: true)
        buffer.append(contentsOf: (0..<short).map(Int64.init))
        return buffer[...]
    }

    func testACopyHoldsTheSameElements() {
        let slice = scratch(longest: 2000, then: 43)
        XCTAssertEqual(slice.exactly, Array(slice))
        XCTAssertEqual(slice.exactly.count, 43)
    }

    func testACopyDoesNotInheritTheBuffersRoom() {
        var buffer: [Int64] = []
        buffer.reserveCapacity(4096)
        buffer.append(contentsOf: (0..<40).map(Int64.init))
        let copy = buffer[...].exactly
        // Grown, so that the copy is really made.
        buffer.append(99)
        XCTAssertEqual(copy.count, 40)
        XCTAssertLessThan(copy.capacity, 128, "room for 40, not for the buffer's 4096")
    }

    func testAnEmptySliceCopiesToAnEmptyArray() {
        let empty: [Int64] = []
        XCTAssertTrue(empty[...].exactly.isEmpty)
    }

    func testAPartialSliceKeepsOnlyItsOwnRange() {
        let buffer = Array<Int64>(0..<100)
        XCTAssertEqual(buffer[10..<15].exactly, [10, 11, 12, 13, 14])
    }
}

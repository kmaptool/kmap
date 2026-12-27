import XCTest

@testable import kmap

final class BarrierIndexTests: XCTestCase {
    /// A small bitmap, so that most ids have a bit in common with a barrier.
    func testOnlyTheBarriersAreHeld() {
        var index = BarrierIndex(bits: 64)
        let barriers = Set((0..<40).map { Int64($0 * 7) })
        index.add(Array(barriers))
        for id in Int64(-10)..<400 { XCTAssertEqual(index.holds(id), barriers.contains(id), "\(id)") }
    }
}

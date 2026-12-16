import XCTest

@testable import kmap

final class InventedIDsTests: XCTestCase {
    func testTheSlicesOfTheRegionsDoNotOverlap() {
        let slices = (0..<700).map { InventedIDs.slice(ofRegion: $0) }
        XCTAssertGreaterThan(slices[0].lowerBound, 1 << 39)
        for (slice, next) in zip(slices, slices.dropFirst()) { XCTAssertEqual(slice.upperBound, next.lowerBound) }
        XCTAssertLessThan(slices[699].upperBound, ContourOutput.nodeIDBase)
    }
}

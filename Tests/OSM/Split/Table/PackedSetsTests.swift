import XCTest

@testable import kmap

final class PackedSetsTests: XCTestCase {
    func testEverySetReadsBackAsItself() {
        var packed = PackedSets()
        for set: [UInt16] in [[], [3], [1, 2, 5]] { packed.append(set) }
        XCTAssertEqual((0..<3).map { Array(packed[$0]) }, [[], [3], [1, 2, 5]])
        XCTAssertEqual(packed.range(of: 2), 1..<4)
    }
}

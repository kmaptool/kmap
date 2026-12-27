import XCTest

@testable import kmap

final class FerrataEndsTallyTests: XCTestCase {
    private func ends(
        _ ways: [[Int64]],
        highway: String? = "via_ferrata",
        after merges: [Int64: Int64] = [:]
    ) -> Set<Int64> {
        var tally = FerrataEndsTally()
        for (id, refs) in ways.enumerated() {
            var block = FerrataEndsTally()
            block.note(way: Int64(id), highway: highway, refs: refs[...])
            tally.add(block)
        }
        return tally.routeEnds(after: merges)
    }

    func testTheJointsOfARouteAreNoEnds() {
        XCTAssertEqual(ends([[1, 2, 3], [3, 4]]), [1, 4])
        XCTAssertEqual(ends([[1, 2, 3], [2, 5]]), [1, 3, 5], "a branch")
        XCTAssertEqual(ends([[1, 2, 3, 1]]), [], "a loop")
        XCTAssertEqual(ends([[1, 2]], highway: "path"), [])
    }

    /// Of a file the last copy, of 2 extracts the first.
    func testARepeatedWayIsOne() {
        func tally(_ refs: [Int64]) -> FerrataEndsTally {
            var tally = FerrataEndsTally()
            tally.note(way: 1, highway: "via_ferrata", refs: refs[...])
            return tally
        }
        var file = tally([1, 2]), joint = file
        file.add(tally([1, 2, 3]))
        XCTAssertEqual(file.routeEnds(after: [:]), [1, 3])
        joint.join(tally([1, 2, 3]))
        XCTAssertEqual(joint.routeEnds(after: [:]), [1, 2])
    }

    func testARouteGoesOnThroughAMerge() {
        XCTAssertEqual(ends([[1, 2], [3, 4]], after: [3: 2]), [1, 4])
        XCTAssertEqual(ends([[1, 2, 5], [3, 4]], after: [3: 2]), [1, 4, 5], "a branch")
        XCTAssertEqual(ends([[1, 2]], after: [2: 7]), [1, 7], "a path goes on")
    }
}

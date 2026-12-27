import XCTest

@testable import kmap

final class ElevationGroundTests: ReliefTestCase {
    func testTheOutlineTrimsTheCellsOfTheBox() async throws {
        try outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7), (34.3, 44.7)])
        let build = context(), ground = ElevationGround(build)
        XCTAssertEqual(ground.cells.count, 4)
        XCTAssertEqual(ground.contourCells.count, 4)
        await ground.trim(log: build.log) { false }
        XCTAssertEqual(ground.cells, [cell(44, 34)])
        XCTAssertEqual(ground.contourCells.count, 1)
    }

    /// It would be a part of the list.
    func testATrimThatWasStoppedIsNotKept() async throws {
        try outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7), (34.3, 44.7)])
        let build = context(), ground = ElevationGround(build)
        await ground.trim(log: build.log) { true }
        XCTAssertEqual(ground.cells.count, 4)
    }

    func testARegionWithNoOutlineKeepsItsCells() async {
        let build = context(), ground = ElevationGround(build)
        await ground.trim(log: build.log) { false }
        XCTAssertEqual(ground.cells.count, 4)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("not trimmed") })
    }
}

import XCTest

@testable import kmap

final class ElevationGroundTests: ReliefTestCase {
    func testTheOutlineTrimsTheCellsOfTheBox() async throws {
        try outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7), (34.3, 44.7)])
        let build = context(), ground = ElevationGround(build.recipe)
        XCTAssertEqual(ground.cells.count, 4)
        XCTAssertEqual(ground.contourCells.count, 4)
        await ground.trim(log: build.log) { false }
        XCTAssertEqual(names(ground.cells), ["N44E034"])
        XCTAssertEqual(ground.contourCells.count, 1)
    }

    /// It would be a part of the list.
    func testATrimThatWasStoppedIsNotKept() async throws {
        try outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7), (34.3, 44.7)])
        let build = context(), ground = ElevationGround(build.recipe)
        await ground.trim(log: build.log) { true }
        XCTAssertEqual(ground.cells.count, 4)
    }

    func testARegionWithNoOutlineKeepsItsCells() async {
        let build = context(), ground = ElevationGround(build.recipe)
        await ground.trim(log: build.log) { false }
        XCTAssertEqual(ground.cells.count, 4)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("not trimmed") })
    }

    private func names(_ cells: [(lat: Int, lon: Int)]) -> [String] {
        cells.map { HGTName.of(lat: $0.lat, lon: $0.lon) }
    }
}

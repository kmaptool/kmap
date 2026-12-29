import XCTest

@testable import kmap

final class MapCoverageTests: XCTestCase {
    private func tile(
        _ name: String,
        _ minLat: Double,
        _ minLon: Double,
        _ maxLat: Double,
        _ maxLon: Double
    ) -> TileBox {
        TileBox(name: name, box: BBox(minLon: minLon, minLat: minLat, maxLon: maxLon, maxLat: maxLat))
    }

    /// An angle is a 24-bit share of the circle.
    func testTheAngleIsAShareOfTheWholeCircle() {
        XCTAssertEqual(MapUnits.degrees(0), 0, accuracy: 1e-9)
        XCTAssertEqual(MapUnits.degrees(Int32(1 << 22)), 90, accuracy: 1e-9)
        XCTAssertEqual(MapUnits.degrees(Int32(-(1 << 22))), -90, accuracy: 1e-9)
    }

    func testTilesThatPartitionTheirBoxLeaveNoHoles() {
        let report = MapCoverage.check(
            [
                tile("a", 0, 0, 1, 1), tile("b", 0, 1, 1, 2),
                tile("c", 1, 0, 2, 1), tile("d", 1, 1, 2, 2)
            ],
            step: 0.25
        )
        XCTAssertNotNil(report)
        XCTAssertTrue(report!.holes.isEmpty)
        XCTAssertEqual(report!.sampled, 64)
        XCTAssertEqual(report!.frame.minLat, 0)
        XCTAssertEqual(report!.frame.maxLon, 2)
    }

    /// 3 tiles of 4.
    func testAMissingTileIsFound() {
        let report = MapCoverage.check(
            [
                tile("a", 0, 0, 1, 1), tile("b", 0, 1, 1, 2), tile("c", 1, 0, 2, 1)
            ],
            step: 0.25
        )
        XCTAssertEqual(report!.holes.count, 16)
        XCTAssertTrue(report!.holes.allSatisfy { $0.lat > 1 && $0.lon > 1 })
    }

    func testTheGroundBetweenFarPartsIsNoHoleButAMissingTileOfAPartIs() {
        let far = [tile("a", 0, 0, 1, 1), tile("b", 0, 1, 1, 2), tile("c", 4, 60, 5, 61), tile("d", 4, 61, 5, 62)]
        XCTAssertEqual(MapCoverage.parts(of: far).map { $0.map(\.name) }, [["a", "b"], ["c", "d"]])
        let whole = MapCoverage.check(far, step: 0.25)
        XCTAssertEqual(whole?.holes.count, 0)
        XCTAssertEqual(whole?.sampled, 64)
        XCTAssertEqual(whole?.frame.maxLon, 62, "the frame is still the whole map's")
        let missing = MapCoverage.check(far + [tile("e", 5, 60, 6, 61)], step: 0.25)
        XCTAssertEqual(missing?.holes.count, 16)
        XCTAssertEqual(missing?.holes.allSatisfy { $0.lat > 5 && $0.lon > 61 }, true)
    }

    /// Fiji: the ground between the sides is no hole, a missing tile is.
    func testAMapAcross180IsCheckedOnEitherSideOfIt() {
        let report = MapCoverage.check(
            [
                tile("a", 0, -180, 1, -179), tile("b", 0, 178, 1, 179), tile("c", 1, 178, 2, 179),
                tile("d", 0, 179, 1, 180)
            ],
            step: 0.25
        )
        XCTAssertEqual(report!.sampled, 16 + 64)
        XCTAssertEqual(report!.holes.count, 16)
        XCTAssertTrue(report!.holes.allSatisfy { $0.lat > 1 && $0.lon > 179 })
        XCTAssertEqual(report!.frame.minLon, 178, "the frame runs from the east side over the seam")
        XCTAssertEqual(report!.frame.maxLon, -179)
    }

    /// The samples are half a step off the edges, as a sample on a shared edge is in both tiles and
    /// would hide a gap.
    func testASampleNeverLandsOnASharedEdge() {
        // 1.0 to 1.001 is in neither.
        let report = MapCoverage.check(
            [
                tile("a", 0, 0, 1, 2), tile("b", 1.001, 0, 2, 2)
            ],
            step: 0.5
        )
        // Thinner than the step.
        XCTAssertTrue(report!.holes.isEmpty)
        let wide = MapCoverage.check(
            [
                tile("a", 0, 0, 1, 2), tile("b", 1.6, 0, 2, 2)
            ],
            step: 0.25
        )
        XCTAssertFalse(wide!.holes.isEmpty)
    }

    func testNoTilesIsNoReport() {
        XCTAssertNil(MapCoverage.check([], step: 0.25))
        XCTAssertNil(MapCoverage.check([tile("a", 0, 0, 1, 1)], step: 0))
    }

    func testASingleTileCoversItself() {
        let report = MapCoverage.check([tile("only", 44, 33, 45, 34)], step: 0.25)
        XCTAssertTrue(report!.holes.isEmpty)
        XCTAssertEqual(report!.sampled, 16)
    }

    /// The north edge is south of the south edge.
    func testADamagedTileDoesNotMoveTheFrame() {
        let report = MapCoverage.check([tile("a", 42.4, 1.4, 42.6, 1.8), tile("b", 42.4, 1.4, -0.9, 1.8)])
        XCTAssertEqual(report?.frame, BBox(minLon: 1.4, minLat: 42.4, maxLon: 1.8, maxLat: 42.6))
        XCTAssertEqual(report?.holes.count, 0)
    }
}

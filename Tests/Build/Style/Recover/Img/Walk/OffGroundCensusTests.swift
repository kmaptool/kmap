import XCTest

@testable import kmap

final class OffGroundCensusTests: ImgFixtureTestCase {
    func testEverySubdivisionIsTalliedByCode() throws {
        let all = try census(off: [BBox]())
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all[0].codes, [slot(0x2a00): 2, slot(0x2b00): 1])
        XCTAssertEqual(all[1].codes, [slot(0x6400): 3])
        XCTAssertEqual(all[0].box.minLon, 10.3, accuracy: 1e-4)
        XCTAssertEqual(all[0].box.maxLat, 50.7, accuracy: 1e-4)
        XCTAssertEqual(all[1].box.maxLon, 12.7, accuracy: 1e-4)
    }

    func testElementsOnTheGroundReadAreLeftOut() throws {
        let west = BBox(minLon: 10.3, minLat: 50.3, maxLon: 10.7, maxLat: 50.7)
        let off = try census(off: [west])
        XCTAssertEqual(off.count, 1, "nothing of the west subdivision is off the ground")
        XCTAssertEqual(off[0].codes, [slot(0x6400): 3])
        // 1000 map units are 0.0215 deg: only that point lies on this ground.
        let sliver = BBox(minLon: 10.51, minLat: 50.4, maxLon: 10.6, maxLat: 50.6)
        let around = try census(off: [sliver])
        XCTAssertEqual(around.count, 2)
        XCTAssertEqual(around[0].codes, [slot(0x2a00): 1, slot(0x2b00): 1])
    }

    func testACodeKeepsItsSecondByte() throws {
        let detail: [FixtureSubdivision] = [
            .init(
                lon: 10.5,
                lat: 50.5,
                halfLon: 0.2,
                halfLat: 0.2,
                points: [.init(type: 0x2f, sub: 0x01), .init(type: 0x2f)]
            )
        ]
        let img = try ImgFixture.container(
            [
                (
                    "63000001", "TRE",
                    TreFixture.tre(bounds: BBox(minLon: 10, minLat: 50, maxLon: 11, maxLat: 51), detail: detail)
                ),
                ("63000001", "RGN", TreFixture.rgn(detail: detail))
            ],
            into: directory
        )
        let all = try OffGroundCensus(img: img, grounds: [], stop: StopFlag()).tallies()
        XCTAssertEqual(all.first?.codes, [slot(0x2f01): 1, slot(0x2f00): 1])
    }

    func testAStopIsACancellation() throws {
        let stop = StopFlag()
        stop.raise()
        XCTAssertThrowsError(try OffGroundCensus(img: try map(), grounds: [], stop: stop).tallies()) {
            XCTAssertTrue($0 is CancellationError, "\($0)")
        }
    }

    func testATileThatDoesNotReadIsLeftOut() throws {
        XCTAssertTrue(try OffGroundCensus(img: try map(rgn: false), grounds: [], stop: StopFlag()).tallies().isEmpty)
    }
}

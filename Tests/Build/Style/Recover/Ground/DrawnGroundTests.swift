import XCTest

@testable import kmap

final class DrawnGroundTests: GroundTestCase {
    func testEverySubdivisionWithDataIsASpotWeighedByItsBytes() throws {
        let tile = BBox(minLon: 1, minLat: 42, maxLon: 8, maxLat: 44)
        let img = try map([
            (
                "63000001", "TRE",
                TreFixture.tre(
                    bounds: tile,
                    detail: [
                        .init(lon: 1.5, lat: 42.5, halfLon: 0.1, halfLat: 0.05, bytes: 900),
                        .init(lon: 5, lat: 43, halfLon: 0.2, halfLat: 0.2, bytes: 0),
                        .init(lon: 7.4, lat: 43.7, halfLon: 0.05, halfLat: 0.05, bytes: 100)
                    ]
                )
            ),
            ("63000001", "RGN", [UInt8](repeating: 0, count: 5000))
        ])
        let drawn = DrawnGround(of: img)
        assertBox(MapFrame.of(img), [1, 42, 8, 44])
        XCTAssertEqual(drawn.tiles.count, 1)
        XCTAssertEqual(
            drawn.spots.map(\.weight),
            [900, 100],
            "the empty subdivision and the coarse level weigh nothing"
        )
        assertBox(drawn.spots[0].box, [1.4, 42.45, 1.6, 42.55])
        assertBox(drawn.spots[1].box, [7.35, 43.65, 7.45, 43.75])
    }

    func testASubdivisionIsCutToItsTile() throws {
        let img = try map([
            (
                "63000001", "TRE",
                TreFixture.tre(
                    bounds: BBox(minLon: 10, minLat: 50, maxLon: 11, maxLat: 51),
                    detail: [.init(lon: 10.95, lat: 50.5, halfLon: 0.1, halfLat: 0.1, bytes: 10)]
                )
            )
        ])
        assertBox(DrawnGround(of: img).spots[0].box, [10.85, 50.4, 11, 50.6])
    }

    func testATileWithoutSubdivisionsIsWeighedWhole() throws {
        let tile = BBox(minLon: 10, minLat: 50, maxLon: 11, maxLat: 51)
        let img = try map([
            ("63000001", "TRE", TreFixture.tre(bounds: tile, detail: [])),
            ("63000001", "RGN", [UInt8](repeating: 0, count: 700))
        ])
        let drawn = DrawnGround(of: img)
        XCTAssertEqual(drawn.spots.map(\.weight), [700])
        assertBox(drawn.spots[0].box, [10, 50, 11, 51])
    }

    func testAMapWithNoSizesIsWeighedByArea() throws {
        let tile = BBox(minLon: 10, minLat: 50, maxLon: 12, maxLat: 51)
        let img = try map([("63000001", "TRE", TreFixture.tre(bounds: tile, detail: []))])
        let spots = DrawnGround(of: img).spots
        XCTAssertEqual(spots.count, 1)
        XCTAssertEqual(spots[0].weight, 2, accuracy: 1e-4, "2 square degrees")
    }

    func testATileAcrossTheAntimeridianKeepsBothSides() throws {
        let img = try map([
            (
                "63000001", "TRE",
                TreFixture.tre(
                    bounds: BBox(minLon: 178, minLat: 60, maxLon: 182, maxLat: 62),
                    detail: [
                        .init(lon: 179, lat: 61, halfLon: 0.1, halfLat: 0.1, bytes: 30),
                        .init(lon: 181, lat: 61, halfLon: 0.1, halfLat: 0.1, bytes: 70),
                        .init(lon: 180, lat: 61, halfLon: 0.1, halfLat: 0.1, bytes: 40)
                    ]
                )
            )
        ])
        let drawn = DrawnGround(of: img)
        assertBox(MapFrame.of(img), [178, 60, 182, 62])
        XCTAssertEqual(drawn.tiles.count, 2)
        assertBox(drawn.tiles[0], [178, 60, 180, 62])
        assertBox(drawn.tiles[1], [-180, 60, -178, 62])
        XCTAssertEqual(drawn.spots.count, 4, "the one on the line is its 2 halves")
        assertBox(drawn.spots[0].box, [178.9, 60.9, 179.1, 61.1])
        assertBox(drawn.spots[1].box, [-179.1, 60.9, -178.9, 61.1])
        assertBox(drawn.spots[2].box, [179.9, 60.9, 180, 61.1])
        assertBox(drawn.spots[3].box, [-180, 60.9, -179.9, 61.1])
        XCTAssertEqual(drawn.spots.map(\.weight)[0...1], [30, 70])
        XCTAssertEqual(drawn.spots[2].weight + drawn.spots[3].weight, 40, accuracy: 1e-9)
        XCTAssertEqual(drawn.spots[2].weight, 20, accuracy: 0.01)
    }

    func testAFileThatIsNoMapDrawsNowhere() throws {
        let img = try map([("63000001", "RGN", [UInt8](repeating: 0, count: 16))])
        let drawn = DrawnGround(of: img)
        XCTAssertTrue(drawn.spots.isEmpty)
        XCTAssertFalse(MapFrame.of(img).isValid)
    }
}

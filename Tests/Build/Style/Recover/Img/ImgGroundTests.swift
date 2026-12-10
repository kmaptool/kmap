import XCTest

@testable import kmap

final class ImgGroundTests: ImgFixtureTestCase {
    func testAGroundIsCutToItsOutline() throws {
        let wide = BBox(minLon: 9, minLat: 49, maxLon: 14, maxLat: 52)
        // All of the west subdivision; of the east one, the ground south of 50.5 deg, holding only
        // the point 500 units south of its middle.
        let outline = region([[(9, 49), (11, 49), (11, 52), (9, 52)], [(12, 50), (13, 50), (13, 50.499), (12, 50.499)]])
        let ground = ImgGround(wide, outline: outline)
        XCTAssertEqual(try reading([ground]), [slot(0x2a00): 2, slot(0x2b00): 1, slot(0x6400): 1])
        let off = try census(off: [ground])
        XCTAssertEqual(off.count, 1)
        XCTAssertEqual(off[0].codes, [slot(0x6400): 2])
        // The rectangle alone holds all 6 points.
        XCTAssertEqual(try reading([ImgGround(wide)]).values.reduce(0, +), 6)
        XCTAssertTrue(try census(off: [ImgGround(wide)]).isEmpty)
    }

    func testAPointPast180LiesOnTheGroundWestOfIt() throws {
        let detail: [FixtureSubdivision] = [
            .init(
                lon: 179.9,
                lat: 50.5,
                halfLon: 0.2,
                halfLat: 0.2,
                points: [.init(type: 0x2a), .init(type: 0x2b, dLon: TreFixture.units(0.15))]
            )
        ]
        let bounds = BBox(minLon: 179, minLat: 50, maxLon: 181, maxLat: 51)
        let img = try ImgFixture.container(
            [
                ("63000001", "TRE", TreFixture.tre(bounds: bounds, detail: detail)),
                ("63000001", "RGN", TreFixture.rgn(detail: detail))
            ],
            into: directory
        )
        var cells: [Int: UInt64] = [:]
        func reading(_ grounds: [ImgGround]) throws -> [Int: Int] {
            var seen: [Int: Int] = [:]
            try ImgElements(img: img, grounds: grounds, extendedAreasAndPoints: true).read(tick: {}) {
                (kind: ElementKind, type: Int, coords: [ImgCoord]) in
                seen[Evidence.slot(kind, type), default: 0] += 1
                cells[type] = GarminGrid.pack(latUnit: coords[0].lat, lonUnit: coords[0].lon)
            }
            return seen
        }
        let east = BBox(minLon: 179, minLat: 50, maxLon: 180, maxLat: 51)
        let west = BBox(minLon: -180, minLat: 50, maxLon: -179, maxLat: 51)
        XCTAssertEqual(try reading([ImgGround(east)]), [slot(0x2a00): 1])
        XCTAssertEqual(try reading([ImgGround(west)]), [slot(0x2b00): 1])
        // Handed over where the ground has it: the cell of the same spot west of 180 deg.
        let spot = ImgCoord(
            lat: Int32(TreFixture.units(50.5)),
            lon: Int32(TreFixture.units(179.9) + TreFixture.units(0.15) - (1 << 24))
        )
        XCTAssertEqual(cells[0x2b00], GarminGrid.pack(latUnit: spot.lat, lonUnit: spot.lon))
        XCTAssertLessThan(spot.lon, 0)
        let outline = region([
            [(179, 50), (180, 50), (180, 51), (179, 51)], [(-180, 50), (-179, 50), (-179, 51), (-180, 51)]
        ])
        XCTAssertEqual(try reading([ImgGround(west, outline: outline)]), [slot(0x2b00): 1])
        XCTAssertEqual(
            try reading([ImgGround(east, outline: outline), ImgGround(west, outline: outline)]),
            [slot(0x2a00): 1, slot(0x2b00): 1]
        )
        let off = try OffGroundCensus(img: img, grounds: [ImgGround(west)], stop: StopFlag()).tallies()
        XCTAssertEqual(off.map(\.codes), [[slot(0x2a00): 1]])
        XCTAssertTrue(
            try OffGroundCensus(
                img: img,
                grounds: [ImgGround(east, outline: outline), ImgGround(west, outline: outline)],
                stop: StopFlag()
            ).tallies().isEmpty
        )
    }

    func testAPointPastMinus180LiesOnTheGroundEastOfIt() throws {
        let detail: [FixtureSubdivision] = [
            .init(
                lon: -179.9,
                lat: 50.5,
                halfLon: 0.2,
                halfLat: 0.2,
                points: [.init(type: 0x2a), .init(type: 0x2b, dLon: -TreFixture.units(0.15))]
            )
        ]
        let bounds = BBox(minLon: -181, minLat: 50, maxLon: -179, maxLat: 51)
        let img = try ImgFixture.container(
            [
                ("63000001", "TRE", TreFixture.tre(bounds: bounds, detail: detail)),
                ("63000001", "RGN", TreFixture.rgn(detail: detail))
            ],
            into: directory
        )
        var seen: [Int: Int32] = [:]
        let east = ImgGround(BBox(minLon: 179, minLat: 50, maxLon: 180, maxLat: 51))
        try ImgElements(img: img, grounds: [east], extendedAreasAndPoints: true).read(tick: {}) {
            (_: ElementKind, type: Int, coords: [ImgCoord]) in
            seen[type] = coords[0].lon
        }
        XCTAssertEqual(seen.keys.sorted(), [0x2b00])
        XCTAssertEqual(seen[0x2b00], Int32(TreFixture.units(-179.9) - TreFixture.units(0.15) + (1 << 24)))
    }

    func testGroundAroundTheOriginIsReadInEveryQuarter() throws {
        let detail: [FixtureSubdivision] = [
            .init(
                lon: 0,
                lat: 0,
                halfLon: 0.2,
                halfLat: 0.2,
                points: [
                    .init(type: 0x2a, dLon: 1000, dLat: 1000), .init(type: 0x2b, dLon: -1000, dLat: 1000),
                    .init(type: 0x2c, dLon: -1000, dLat: -1000), .init(type: 0x2d, dLon: 1000, dLat: -1000),
                    .init(type: 0x2e)
                ]
            )
        ]
        let bounds = BBox(minLon: -1, minLat: -1, maxLon: 1, maxLat: 1)
        let img = try ImgFixture.container(
            [
                ("63000001", "TRE", TreFixture.tre(bounds: bounds, detail: detail)),
                ("63000001", "RGN", TreFixture.rgn(detail: detail))
            ],
            into: directory
        )
        func reading(_ grounds: [ImgGround]) throws -> [Int: ImgCoord] {
            var seen: [Int: ImgCoord] = [:]
            try ImgElements(img: img, grounds: grounds, extendedAreasAndPoints: true).read(tick: {}) {
                (_: ElementKind, type: Int, coords: [ImgCoord]) in
                seen[type] = coords[0]
            }
            return seen
        }
        func off(_ grounds: [ImgGround]) throws -> [Int] {
            try OffGroundCensus(img: img, grounds: grounds, stop: StopFlag()).tallies().flatMap(\.codes.keys).sorted()
        }
        // 1000 map units are 0.0215 deg.
        let quarters: [(BBox, Int, Int32, Int32)] = [
            (BBox(minLon: 0.01, minLat: 0.01, maxLon: 1, maxLat: 1), 0x2a00, 1000, 1000),
            (BBox(minLon: -1, minLat: 0.01, maxLon: -0.01, maxLat: 1), 0x2b00, -1000, 1000),
            (BBox(minLon: -1, minLat: -1, maxLon: -0.01, maxLat: -0.01), 0x2c00, -1000, -1000),
            (BBox(minLon: 0.01, minLat: -1, maxLon: 1, maxLat: -0.01), 0x2d00, 1000, -1000)
        ]
        let all = [0x2a00, 0x2b00, 0x2c00, 0x2d00, 0x2e00]
        for (box, type, lon, lat) in quarters {
            let read = try reading([ImgGround(box)])
            XCTAssertEqual(read.keys.sorted(), [type])
            XCTAssertEqual(read[type]?.lon, lon)
            XCTAssertEqual(read[type]?.lat, lat)
            XCTAssertEqual(try off([ImgGround(box)]), all.filter { $0 != type }.map(slot))
        }
        let origin = try reading([ImgGround(BBox(minLon: 0, minLat: 0, maxLon: 0, maxLat: 0))])
        XCTAssertEqual(origin.keys.sorted(), [0x2e00])
        XCTAssertEqual(origin[0x2e00]?.lon, 0)
        XCTAssertEqual(origin[0x2e00]?.lat, 0)
        XCTAssertEqual(try reading([ImgGround(bounds)]).count, 5)
        XCTAssertTrue(try off([ImgGround(bounds)]).isEmpty)
        let west = region([[(-1, -1), (-0.01, -1), (-0.01, 1), (-1, 1)]])
        let ground = ImgGround(bounds, outline: west)
        XCTAssertEqual(try reading([ground]).keys.sorted(), [0x2b00, 0x2c00])
        XCTAssertEqual(try off([ground]), [0x2a00, 0x2d00, 0x2e00].map(slot))
    }

    private func reading(_ grounds: [ImgGround]) throws -> [Int: Int] {
        var seen: [Int: Int] = [:]
        try ImgElements(img: try map(), grounds: grounds, extendedAreasAndPoints: true).read(tick: {}) {
            (kind: ElementKind, type: Int, _: [ImgCoord]) in
            seen[Evidence.slot(kind, type), default: 0] += 1
        }
        return seen
    }
}

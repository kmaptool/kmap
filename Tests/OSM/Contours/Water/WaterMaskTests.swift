import XCTest

@testable import kmap

/// The surface of a lake is level, so it has no contours.
final class WaterMaskTests: XCTestCase {
    private func square(_ lat: Double, _ lon: Double, side: Double, part: WaterRingPart = .pond) -> WaterRing {
        let corners = [(lat, lon), (lat, lon + side), (lat + side, lon + side), (lat + side, lon), (lat, lon)]
        return WaterRing(points: corners.flatMap { [Float($0.0), Float($0.1)] }, part: part)
    }

    private func water(_ rings: WaterRing...) -> WaterBodies {
        var bodies = WaterBodies()
        for ring in rings { bodies.add(ring) }
        return bodies
    }

    private func line(_ points: (Double, Double)..., closed: Bool = false) -> ContourLine {
        ContourLine(elevation: 100, points: points.map { (lat: $0.0, lon: $0.1) }, closed: closed)
    }

    /// The tracer has nodes on the north and the east edge of a cell.
    func testTheNorthAndEastEdgesAreOfTheCellToo() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.9, 34.9, side: 0.2))))
        XCTAssertTrue(mask.isWater(lat: 45, lon: 34.95))
        XCTAssertTrue(mask.isWater(lat: 44.95, lon: 35))
        XCTAssertFalse(mask.isWater(lat: 45.001, lon: 34.95), "past the edge is another cell's")
    }

    func testACellWithoutWaterBuildsNothing() {
        XCTAssertNil(WaterMask(cellAt: 44, 34, water: WaterBodies()))
        XCTAssertNil(
            WaterMask(cellAt: 50, 50, water: water(square(44.4, 34.4, side: 0.1))),
            "the lake is in another cell"
        )
    }

    func testALakeIsWetInsideAndDryOutside() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.4, 34.4, side: 0.1))))
        XCTAssertTrue(mask.isWater(lat: 44.45, lon: 34.45))
        XCTAssertFalse(mask.isWater(lat: 44.39, lon: 34.45))
        XCTAssertFalse(mask.isWater(lat: 44.45, lon: 34.51))
        XCTAssertFalse(mask.isWater(lat: 43.5, lon: 34.45), "outside the cell is never wet")
    }

    func testAnIslandAsLargeAsItsLakeIsDry() throws {
        let lake = square(44.4, 34.4, side: 0.1, part: .shore(0)),
            island = square(44.4, 34.4, side: 0.1, part: .island(0))
        for rings in [water(lake, island), water(island, lake)] {
            let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: rings))
            XCTAssertFalse(mask.isWater(lat: 44.45, lon: 34.45))
        }
    }

    /// Closed straight, it would dry a bay of the lake.
    func testACutIslandGivesWayToTheWholeOne() throws {
        let lake = square(44.1, 34.1, side: 0.8, part: .shore(0))
        func island(_ corners: [(Double, Double)], _ part: WaterRingPart) -> WaterRing {
            WaterRing(points: (corners + corners.prefix(1)).flatMap { [Float($0.0), Float($0.1)] }, part: part)
        }
        let arms = [(44.6, 34.4), (44.3, 34.4), (44.3, 34.6), (44.6, 34.6)]
        let whole = island(arms + [(44.6, 34.7), (44.2, 34.7), (44.2, 34.3), (44.6, 34.3)], .island(0))
        let cut = island(arms, .cutIsland(0)), other = island(arms, .cutIsland(1))
        for (rings, isWet) in [
            ([lake, whole], true), ([lake, whole, cut], true), ([cut, whole, lake], true), ([lake, cut], false),
            ([lake, whole, other], true)
        ] {
            var bodies = WaterBodies()
            for ring in rings { bodies.add(ring) }
            let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
            XCTAssertEqual(mask.isWater(lat: 44.5, lon: 34.5), isWet, "\(rings.count)")
        }
    }

    /// Whichever of its points the cut one begins at.
    func testACutIslandThatTouchesAWholeOneIsDry() throws {
        let lake = square(44.1, 34.1, side: 0.8, part: .shore(0))
        let whole = square(44.3, 34.3, side: 0.2, part: .island(0))
        let corners = [(44.5, 34.5), (44.5, 34.7), (44.7, 34.7), (44.7, 34.5)]
        for start in corners.indices {
            let turned = (0...4).map { corners[(start + $0) % 4] }
            let cut = WaterRing(points: turned.flatMap { [Float($0.0), Float($0.1)] }, part: .cutIsland(0))
            let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(lake, whole, cut)))
            XCTAssertFalse(mask.isWater(lat: 44.6, lon: 34.6), "\(start)")
        }
    }

    /// 1 extract has the longitudes of the island past 180 deg.
    func testACutIslandAcross180GivesWayToTheWholeOne() throws {
        func ring(_ corners: [(Double, Double)], _ part: WaterRingPart) -> WaterRing {
            WaterRing(points: (corners + corners.prefix(1)).flatMap { [Float($0.0), Float($0.1)] }, part: part)
        }
        let arms = [(65.6, 179.5), (65.3, 179.5), (65.3, -179.5), (65.6, -179.5)]
        let whole = ring(arms + [(65.6, -179.25), (65.2, -179.25), (65.2, 179.25), (65.6, 179.25)], .island(0))
        XCTAssertTrue(whole.continued.hasPoints(of: ring(arms, .cutIsland(0)).continued))
        XCTAssertTrue(whole.continued.hasPoints(of: ring(Array(arms[2...]) + arms[..<2], .cutIsland(0)).continued))
        XCTAssertFalse(ring(arms, .island(0)).continued.hasPoints(of: whole.continued))
    }

    func testAnIslandIsDryAndAPondOnItIsWetAgain() throws {
        let lake = square(44.2, 34.2, side: 0.6, part: .shore(0))
        let island = square(44.4, 34.4, side: 0.2, part: .island(0))
        let pond = square(44.48, 34.48, side: 0.04)
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(lake, island, pond)))
        XCTAssertTrue(mask.isWater(lat: 44.3, lon: 34.3), "the lake")
        XCTAssertFalse(mask.isWater(lat: 44.42, lon: 34.42), "the island")
        XCTAssertTrue(mask.isWater(lat: 44.5, lon: 34.5), "the pond on the island")
    }

    /// A lake mapped as a multipolygon of its own on another lake's island: the island is
    /// cut out of its own lake only.
    func testAnIslandCutsOnlyItsOwnLake() throws {
        var bodies = water(
            square(44.1, 34.1, side: 0.8, part: .shore(0)),
            square(44.3, 34.3, side: 0.4, part: .island(0))
        )
        // They are filled in any order: some of the many come before the big one.
        for lake in 1...50 {
            let lat = 44.31 + Double(lake) * 0.007
            bodies.add(square(lat, 34.45, side: 0.004, part: .shore(Int64(lake))))
            bodies.add(square(lat, 34.46, side: 0.002, part: .island(Int64(lake))))
        }
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
        XCTAssertTrue(mask.isWater(lat: 44.2, lon: 34.2), "the big lake")
        XCTAssertFalse(mask.isWater(lat: 44.35, lon: 34.35), "its island")
        for lake in 1...50 {
            XCTAssertTrue(mask.isWater(lat: 44.312 + Double(lake) * 0.007, lon: 34.452), "\(lake) on the island")
        }
    }

    /// As a second outer ring of the multipolygon.
    func testALakeOnAnIslandOfItsOwnMultipolygonIsWet() throws {
        let rings = [
            square(44.1, 34.1, side: 0.8, part: .shore(5)), square(44.3, 34.3, side: 0.4, part: .island(5)),
            square(44.4, 34.4, side: 0.2, part: .shore(5)), square(44.45, 34.45, side: 0.1, part: .island(5))
        ]
        for order in [rings, rings.reversed()] {
            var bodies = WaterBodies()
            for ring in order { bodies.add(ring) }
            let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
            XCTAssertEqual(
                [44.2, 44.35, 44.42, 44.5].map { mask.isWater(lat: $0, lon: $0 - 10) },
                [true, false, true, false]
            )
        }
    }

    func testTwoLakesWithIslandsAreBothWet() throws {
        let mask = try XCTUnwrap(
            WaterMask(
                cellAt: 44,
                34,
                water: water(
                    square(44.1, 34.1, side: 0.3, part: .shore(0)),
                    square(44.2, 34.2, side: 0.1, part: .island(0)),
                    square(44.5, 34.5, side: 0.3, part: .shore(1)),
                    square(44.6, 34.6, side: 0.1, part: .island(1))
                )
            )
        )
        for lake in [0.0, 0.4] {
            XCTAssertTrue(mask.isWater(lat: 44.15 + lake, lon: 34.15 + lake))
            XCTAssertFalse(mask.isWater(lat: 44.25 + lake, lon: 34.25 + lake))
        }
    }

    func testTheOrderTheRingsArriveInDoesNotMatter() throws {
        let lake = square(44.2, 34.2, side: 0.6, part: .shore(0))
        let island = square(44.4, 34.4, side: 0.2, part: .island(0))
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(island, lake)))
        XCTAssertFalse(mask.isWater(lat: 44.5, lon: 34.5), "an island is cut out whenever it is listed")
    }

    func testALakeAcrossTwoCellsIsInBoth() throws {
        let bodies = water(square(44.9, 34.9, side: 0.2))
        XCTAssertTrue(try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies)).isWater(lat: 44.95, lon: 34.95))
        XCTAssertTrue(try XCTUnwrap(WaterMask(cellAt: 45, 35, water: bodies)).isWater(lat: 45.05, lon: 35.05))
        XCTAssertNotNil(WaterMask(cellAt: 44, 35, water: bodies))
    }

    func testAContourStopsAtOneShoreAndResumesAtTheOther() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.4, 34.4, side: 0.1))))
        // West to east across the lake: 2 points on each side, 2 in the water.
        let crossing = line(
            (44.45, 34.30),
            (44.45, 34.38),
            (44.45, 34.42),
            (44.45, 34.48),
            (44.45, 34.52),
            (44.45, 34.60)
        )
        let pieces = mask.clip([crossing])
        XCTAssertEqual(pieces.count, 2)
        let west = try XCTUnwrap(pieces.first), east = try XCTUnwrap(pieces.last)
        // Each piece ends at the shore, within 1/64 of this segment.
        let step = 0.04 / 64
        XCTAssertEqual(west.points.last?.lon ?? 0, 34.4, accuracy: step + 0.0002)
        XCTAssertEqual(east.points.first?.lon ?? 0, 34.5, accuracy: step + 0.0002)
        XCTAssertLessThanOrEqual(west.points.last?.lon ?? 99, 34.4 + 0.0002, "and on the dry side of it")
        XCTAssertGreaterThanOrEqual(east.points.first?.lon ?? 0, 34.5 - 0.0002)
        XCTAssertEqual(west.points.first?.lon, 34.30)
        XCTAssertEqual(east.points.last?.lon, 34.60)
        XCTAssertTrue(pieces.allSatisfy { $0.elevation == 100 && !$0.closed })
        for piece in pieces {
            for point in piece.points.dropFirst().dropLast() {
                XCTAssertFalse(mask.isWater(lat: point.lat, lon: point.lon))
            }
        }
    }

    func testAContourOverDryGroundIsLeftExactlyAsItWas() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.4, 34.4, side: 0.1))))
        let dry = line((44.1, 34.1), (44.1, 34.2), (44.2, 34.2), (44.1, 34.1), closed: true)
        let pieces = mask.clip([dry])
        XCTAssertEqual(pieces.count, 1)
        XCTAssertEqual(pieces[0].points.count, 4)
        XCTAssertTrue(pieces[0].closed, "a ring that stays dry all the way round stays closed")
    }

    func testAContourWhollyInTheWaterIsNotDrawn() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.4, 34.4, side: 0.1))))
        XCTAssertTrue(mask.clip([line((44.42, 34.42), (44.45, 34.45), (44.48, 34.48))]).isEmpty)
    }

    func testARingCutByTheShoreIsOpenFromThenOn() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.4, 34.4, side: 0.1))))
        let ring = line(
            (44.45, 34.30),
            (44.45, 34.45),
            (44.60, 34.45),
            (44.60, 34.30),
            (44.45, 34.30),
            closed: true
        )
        let pieces = mask.clip([ring])
        XCTAssertFalse(pieces.isEmpty)
        XCTAssertTrue(pieces.allSatisfy { !$0.closed })
    }

    /// 2 lakes `gap` degrees apart and a contour across both, 1 point in the gap.
    private func pieces(acrossGap gap: Double) throws -> [ContourLine] {
        let west = square(44.40, 34.40, side: 0.05)
        let east = square(44.40, 34.45 + gap, side: 0.05)
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(west, east)))
        return mask.clip([
            line(
                (44.425, 34.30),
                (44.425, 34.42),
                (44.425, 34.45 + gap / 2),
                (44.425, 34.48),
                (44.425, 34.60)
            )
        ])
    }

    func testAScrapBetweenTwoShoresIsDropped() throws {
        // About 24 m of ground.
        let pieces = try pieces(acrossGap: 0.0003)
        XCTAssertEqual(pieces.count, 2, "the line up to the first lake and on from the second")
        XCTAssertEqual(pieces.first?.points.first?.lon, 34.30)
        XCTAssertEqual(pieces.last?.points.last?.lon, 34.60)
    }

    func testAStretchOfGroundBetweenTwoShoresIsKept() throws {
        // About 80 m: a real isthmus.
        XCTAssertEqual(try pieces(acrossGap: 0.001).count, 3)
    }

    /// 3 cells of the mask are 46 m from south to north, and half that from west to east.
    func testAScrapIsMeasuredInMetresOfItsLatitude() throws {
        let cell = 1.0 / 7200, gap = 3 * cell
        let west = square(60.4, 34.4, side: 0.05), east = square(60.4, 34.45 + gap, side: 0.05)
        let mask = try XCTUnwrap(WaterMask(cellAt: 60, 34, water: water(west, east)))
        let along = mask.clip([
            line((60.42, 34.3), (60.42, 34.42), (60.42, 34.45 + gap / 2), (60.42, 34.48), (60.42, 34.6))
        ])
        XCTAssertEqual(along.count, 2)
    }

    func testAShortPieceAtTheEndOfALineIsKept() throws {
        // Its other half may be in the next cell.
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.4, 34.4, side: 0.1))))
        let fromTheWest = mask.clip([line((44.45, 34.3999), (44.45, 34.42))])
        XCTAssertEqual(fromTheWest.count, 1, "starts on dry ground, ends at the shore")
        let intoTheEast = mask.clip([line((44.45, 34.48), (44.45, 34.5001))])
        XCTAssertEqual(intoTheEast.count, 1, "starts at the shore, ends on dry ground")
    }

    func testTheThresholdIsTwoRasterCells() {
        XCTAssertEqual(WaterMask.shortestBetweenShores, 2 * 111_320.0 / 7200, accuracy: 1e-9)
        XCTAssertGreaterThan(WaterMask.shortestBetweenShores, 25)
        XCTAssertLessThan(WaterMask.shortestBetweenShores, 35)
    }

    /// A plain scanline fill: every edge for every row.
    private static func plainWet(_ ring: WaterRing, side: Int, minLat: Double, minLon: Double) -> Set<Int> {
        var wet = Set<Int>()
        let n = ring.count
        var loLat = Double.infinity, hiLat = -Double.infinity
        for i in 0..<n { loLat = min(loLat, ring.lat(i)); hiLat = max(hiLat, ring.lat(i)) }
        let scale = Double(side)
        let firstRow = max(0, Int(((loLat - minLat) * scale).rounded(.down)))
        let lastRow = min(side - 1, Int(((hiLat - minLat) * scale).rounded(.down)))
        guard firstRow <= lastRow else { return wet }
        for row in firstRow...lastRow {
            let y = minLat + (Double(row) + 0.5) / scale
            var crossings: [Double] = []
            var j = n - 1
            for i in 0..<n {
                let yi = ring.lat(i), yj = ring.lat(j)
                if (yi > y) != (yj > y) {
                    crossings.append((ring.lon(j) - ring.lon(i)) * (y - yi) / (yj - yi) + ring.lon(i))
                }
                j = i
            }
            guard crossings.count >= 2 else { continue }
            crossings.sort()
            var at = 0
            while at + 1 < crossings.count {
                let from = max(0, Int(((crossings[at] - minLon) * scale - 0.5).rounded(.up)))
                let upTo = min(side - 1, Int(((crossings[at + 1] - minLon) * scale - 0.5).rounded(.down)))
                if from <= upTo { for column in from...upTo { wet.insert(row * side + column) } }
                at += 2
            }
        }
        return wet
    }

    func testTheBucketedFillMatchesThePlainScanOnRaggedShores() throws {
        // A long jagged shore, compared with the plain fill.
        var random = SplitMix64(state: 20_260_930)
        let side = WaterCells.perDegree
        for _ in 0..<2 {
            var points: [Float] = []
            let count = 700
            for k in 0..<count {
                let angle = Double(k) / Double(count) * 2 * Double.pi
                let radius = 0.3 + Double.random(in: -0.05...0.05, using: &random)
                points.append(Float(44.5 + radius * sin(angle)))
                points.append(Float(34.5 + radius * cos(angle)))
            }
            points.append(points[0]); points.append(points[1])
            let ring = WaterRing(points: points, part: .pond)
            let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(ring)))
            let wet = Self.plainWet(ring, side: side, minLat: 44, minLon: 34)
            for _ in 0..<8000 {
                let row = Int.random(in: 0..<side, using: &random), column = Int.random(in: 0..<side, using: &random)
                let lat = 44 + (Double(row) + 0.5) / Double(side), lon = 34 + (Double(column) + 0.5) / Double(side)
                XCTAssertEqual(
                    mask.isWater(lat: lat, lon: lon),
                    wet.contains(row * side + column),
                    "row \(row) column \(column)"
                )
            }
        }
    }

    /// Or the halves of a contour would end apart.
    func testBothCellsOfASeamAgreeAboutItsWater() throws {
        var random = SplitMix64(state: 7), bodies = WaterBodies()
        for number in 0..<400 {
            let centre = (lat: 45.0, lon: 34 + Double(number) / 400)
            let points = (0..<7).flatMap { corner -> [Float] in
                let angle = Double(corner % 6) / 6 * 2 * .pi, radius = Double.random(in: 1e-5...8e-4, using: &random)
                return [Float(centre.lat + radius * sin(angle)), Float(centre.lon + radius * cos(angle))]
            }
            let turned = stride(from: 0, to: points.count, by: 2).flatMap { [points[$0 + 1] + 11, points[$0] - 10] }
            bodies.add(WaterRing(points: points, part: .pond))
            bodies.add(WaterRing(points: turned, part: .shore(Int64(number))))
        }
        let south = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
        let north = try XCTUnwrap(WaterMask(cellAt: 45, 34, water: bodies))
        var wet = 0
        for column in 0..<14_400 {
            let lon = 34 + Double(column) / 14_400
            XCTAssertEqual(south.isWater(lat: 45, lon: lon), north.isWater(lat: 45, lon: lon), "\(lon)")
            wet += south.isWater(lat: 45, lon: lon) ? 1 : 0
        }
        XCTAssertGreaterThan(wet, 100)
        guard let west = WaterMask(cellAt: 45, 34, water: bodies), let east = WaterMask(cellAt: 45, 35, water: bodies)
        else { return XCTFail("no water at 35 E") }
        for row in 0..<14_400 {
            let lat = 45 + Double(row) / 14_400
            XCTAssertEqual(west.isWater(lat: lat, lon: 35), east.isWater(lat: lat, lon: 35), "\(lat)")
        }
    }

    /// The points of a straight run are dropped.
    func testALakeBetween2PointsCutsTheSegment() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water(square(44.4, 34.4, side: 0.1))))
        let pieces = mask.clip([line((44.45, 34.1), (44.45, 34.9))])
        XCTAssertEqual(pieces.count, 2)
        XCTAssertEqual(pieces.first?.points.last?.lon ?? 0, 34.4, accuracy: 1 / 7200)
        XCTAssertEqual(pieces.last?.points.first?.lon ?? 0, 34.5, accuracy: 1 / 7200)
    }
}

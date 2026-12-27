import XCTest

@testable import kmap

/// Cut too little, mountains are drawn over unmapped ground. Cut too much, slopes are lost.
final class GroundMaskTests: XCTestCase {
    private func mask(_ poly: String) -> GroundMask? {
        PolyFile.outline(poly).flatMap { GroundMask(of: [$0]) }
    }

    func testInsideIsInsideAndFarOutsideIsNot() throws {
        let m = try XCTUnwrap(mask(PolyFixture.square))
        XCTAssertTrue(m.keeps(lat: 40.5, lon: 10.5))
        XCTAssertFalse(m.keeps(lat: 40.5, lon: 12.0))
        XCTAssertFalse(m.keeps(lat: 43.0, lon: 10.5))
        XCTAssertFalse(m.keeps(lat: 40.5, lon: 8.0))
    }

    func testTheMaskReachesAShadePastTheOutline() throws {
        // An extract is cut a little past its outline, so the contour reaches the edge of the data.
        let m = try XCTUnwrap(mask(PolyFixture.square))
        XCTAssertTrue(m.keeps(lat: 40.5, lon: 11.03))
        XCTAssertTrue(m.keeps(lat: 41.03, lon: 10.5))
        // Half a degree is too far.
        XCTAssertFalse(m.keeps(lat: 40.5, lon: 11.5))
    }

    /// As large as Russia.
    func testACountryOfAnySizeIsAFewMegabytes() throws {
        let corners = [(30.0, 40.0), (180, 40), (180, 80), (30, 80)].map { "   \($0.0) \($0.1)" }
        let m = try XCTUnwrap(mask((["wide", "1"] + corners + ["END", "END"]).joined(separator: "\n")))
        XCTAssertEqual(m.cell, 0.02)
        XCTAssertTrue(m.keeps(lat: 60, lon: 100))
        XCTAssertFalse(m.keeps(lat: 39.8, lon: 100))
    }

    func testAHoleStaysAHole() throws {
        let poly = """
            with-hole
            1
               10.0 40.0
               11.0 40.0
               11.0 41.0
               10.0 41.0
            END
            !2
               10.3 40.3
               10.7 40.3
               10.7 40.7
               10.3 40.7
            END
            END
            """
        let m = try XCTUnwrap(mask(poly))
        XCTAssertFalse(m.keeps(lat: 40.5, lon: 10.5), "the middle of the hole is ground")
        XCTAssertTrue(m.keeps(lat: 40.9, lon: 10.5))
    }

    func testTwoRegionsAreOneGround() throws {
        // To the union of the regions.
        let a = try XCTUnwrap(PolyFile.outline(PolyFixture.square))
        let b = try XCTUnwrap(
            PolyFile.outline(
                """
                neighbour
                1
                   11.0 40.0
                   12.0 40.0
                   12.0 41.0
                   11.0 41.0
                END
                END
                """
            )
        )
        let m = try XCTUnwrap(GroundMask(of: [a, b]))
        XCTAssertTrue(m.keeps(lat: 40.5, lon: 10.5))
        XCTAssertTrue(m.keeps(lat: 40.5, lon: 11.5))
        XCTAssertFalse(m.keeps(lat: 40.5, lon: 12.5))
    }

    func testOneRegionsHoleKeepsTheRegionThatFillsIt() throws {
        // Lesotho is a hole in the outline of South Africa. A map of both has it.
        let outer = try XCTUnwrap(
            PolyFile.outline(
                """
                outer
                1
                   10.0 40.0
                   11.0 40.0
                   11.0 41.0
                   10.0 41.0
                END
                !2
                   10.3 40.3
                   10.7 40.3
                   10.7 40.7
                   10.3 40.7
                END
                END
                """
            )
        )
        let inner = try XCTUnwrap(
            PolyFile.outline(
                """
                inner
                1
                   10.3 40.3
                   10.7 40.3
                   10.7 40.7
                   10.3 40.7
                END
                END
                """
            )
        )
        for regions in [[outer, inner], [inner, outer]] {
            let m = try XCTUnwrap(GroundMask(of: regions))
            XCTAssertTrue(m.keeps(lat: 40.5, lon: 10.5))
            XCTAssertTrue(m.keeps(lat: 40.9, lon: 10.5))
            XCTAssertFalse(m.keeps(lat: 40.5, lon: 12.5))
        }
        XCTAssertFalse(try XCTUnwrap(GroundMask(of: [outer])).keeps(lat: 40.5, lon: 10.5))
    }

    private func line(
        _ points: [(Double, Double)],
        elevation: Int = 100,
        closed: Bool = false
    ) -> ContourLine {
        ContourLine(
            elevation: elevation,
            points: points.map { (lat: $0.0, lon: $0.1) },
            closed: closed
        )
    }

    func testALineIsCutIntoItsRunsOnCoveredGround() throws {
        let m = try XCTUnwrap(mask(PolyFixture.square))
        // In, out past the eastern border, in again: 2 clean pieces.
        let crossing = line([
            (40.5, 10.4), (40.5, 10.6), (40.5, 11.4),
            (40.5, 11.6), (40.5, 10.8), (40.5, 10.7)
        ])
        let cut = m.clip([crossing])
        XCTAssertEqual(cut.count, 2)
        // Each goes on to the edge.
        let edge = 11 + GroundMask.margin
        XCTAssertEqual(cut.map(\.points.count), [3, 3])
        XCTAssertEqual(cut[0].points[2].lon, edge, accuracy: 2 * m.cell)
        XCTAssertEqual(cut[1].points[0].lon, edge, accuracy: 2 * m.cell)
        XCTAssertTrue(cut.allSatisfy { $0.elevation == 100 })
        XCTAssertTrue(cut.allSatisfy { !$0.closed })
    }

    func testALineEntirelyOffTheGroundIsNotDrawnAtAll() throws {
        let m = try XCTUnwrap(mask(PolyFixture.square))
        let outside = line([(43.2, 42.5), (43.3, 42.6), (43.4, 42.7)])
        XCTAssertTrue(m.clip([outside]).isEmpty)
    }

    func testALineEntirelyInsideComesThroughUntouched() throws {
        let m = try XCTUnwrap(mask(PolyFixture.square))
        let ring = line(
            [(40.4, 10.4), (40.4, 10.6), (40.6, 10.6), (40.6, 10.4)],
            closed: true
        )
        let kept = m.clip([ring])
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(kept[0].points.count, 4)
        XCTAssertTrue(kept[0].closed, "an untouched ring stays a ring")
    }

    func testACutRingStopsClaimingToBeClosed() throws {
        // Closed, a cut ring would have an edge across the gap.
        let m = try XCTUnwrap(mask(PolyFixture.square))
        let ring = line(
            [(40.5, 10.5), (40.5, 11.4), (40.6, 11.4), (40.6, 10.5)],
            closed: true
        )
        let cut = m.clip([ring])
        XCTAssertTrue(cut.allSatisfy { !$0.closed })
    }

    func testASingleStrandedPointIsDroppedNotDrawn() throws {
        // 1 point on covered ground between 2 excursions is not a line.
        let m = try XCTUnwrap(mask(PolyFixture.square)), step = m.cell / 10
        let edge = try XCTUnwrap(stride(from: 11, to: 12, by: step).first { !m.keeps(lat: 40.5, lon: $0) })
        let graze = line([(40.5, edge), (40.5, edge - step), (40.5, edge)])
        XCTAssertTrue(m.keeps(lat: 40.5, lon: edge - step))
        XCTAssertTrue(m.clip([graze]).isEmpty)
    }

    /// A plane has contours of 2 points.
    func testALineOverTheGroundWithBothEndsOffItIsKept() throws {
        let m = try XCTUnwrap(mask(PolyFixture.square))
        let cut = m.clip([line([(40.5, 9), (40.5, 12)])])
        XCTAssertEqual(cut.count, 1)
        XCTAssertEqual(cut[0].points.first?.lon ?? 0, 10 - GroundMask.margin, accuracy: 2 * m.cell)
        XCTAssertEqual(cut[0].points.last?.lon ?? 0, 11 + GroundMask.margin, accuracy: 2 * m.cell)
    }

    /// Or a mask of the globe would take gigabytes.
    func testALargeGroundHasLargerCells() throws {
        let small = try XCTUnwrap(mask(PolyFixture.square))
        let ring = OutlineRing(points: [(0, 0), (30, 0), (30, 30), (0, 30)])
        let large = try XCTUnwrap(GroundMask(of: [RegionOutline(rings: [ring])]))
        XCTAssertEqual(large.cell, small.cell * 2)
        XCTAssertTrue(large.keeps(lat: 15, lon: 15))
        XCTAssertFalse(large.keeps(lat: 15, lon: 30.2))
    }

    func testTheGroundOfAnOutlinePast180DegIsOnBothSides() throws {
        let ring = OutlineRing(points: [(170, 60), (190, 60), (190, 62), (170, 62)])
        let mask = try XCTUnwrap(GroundMask(of: [RegionOutline(rings: [ring])]))
        XCTAssertTrue(mask.keeps(lat: 61, lon: 175) && mask.keeps(lat: 61, lon: -175))
        XCTAssertFalse(mask.keeps(lat: 61, lon: -165) || mask.keeps(lat: 61, lon: 0))
    }
}

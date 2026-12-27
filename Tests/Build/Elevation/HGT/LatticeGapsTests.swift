import XCTest

@testable import kmap

final class LatticeGapsTests: XCTestCase {
    /// The first sample is that many arc-seconds from the north-west corner of the cell, inwards.
    private func covers(
        _ cell: DegreeCell = cell(44, 34),
        south: Double = 0,
        east: Double = 0,
        columns: Int = 3600,
        rows: Int = 3600
    ) throws -> Bool {
        let second = 1.0 / 3600
        let file = TIFFBuilder.file { _ in
            [
                TIFFBuilder.double(.modelPixelScale, [second, second, 0]),
                TIFFBuilder.double(
                    .modelTiepoint,
                    [0, 0, 0, Double(cell.lon) + east * second, Double(cell.lat + 1) - south * second, 0]
                ),
                TIFFBuilder.short(.geoKeyDirectory, 1, 1, 0, 1, 1025, 0, 1, 2)
            ]
        }
        let tags = try GeoTIFFTags(file, order: try XCTUnwrap(TIFFOrder(opening: file)))
        let lattice = try XCTUnwrap(ArcLattice(try GeoTIFFPlacement(tags))).turned(to: cell)
        return LatticeGaps(lattice, columns: columns, rows: rows, in: cell).areWithinAStep
    }

    func testARasterEndsNoMoreThanAStepFromEachEdge() throws {
        XCTAssertTrue(try covers())
        XCTAssertTrue(try covers(south: 0.5, east: 0.5))
        XCTAssertTrue(try covers(south: -5, east: -5, columns: 3610, rows: 3610), "past every edge")
        XCTAssertFalse(try covers(columns: 3599))
        XCTAssertFalse(try covers(rows: 3599))
        XCTAssertFalse(try covers(south: 1.5, rows: 3610))
        XCTAssertFalse(try covers(east: 1.5, columns: 3610))
    }

    func testARasterOfAnotherCellDoesNotCoverThisOne() throws {
        for (south, east) in [(3600.0, 0.0), (-3600, 0), (0, 3600), (0, -3600)] {
            XCTAssertFalse(try covers(south: south, east: east), "\(south) \(east)")
        }
    }

    /// The longitude of the meridian is written as 180 or as -180.
    func testARasterMayBeAWholeTurnAway() throws {
        XCTAssertTrue(try covers(cell(44, -180), east: 360 * 3600))
        XCTAssertTrue(try covers(cell(44, -180), east: 360 * 3600 - 0.5, columns: 3601))
        XCTAssertTrue(try covers(cell(44, 179), east: -360 * 3600))
    }

    func testARasterOfTheGlobeCoversEveryCell() throws {
        for lon in [-180, -10, 0, 10, 170, 179] {
            XCTAssertTrue(try covers(cell(44, lon), east: Double(-180 - lon) * 3600, columns: 360 * 3600), "\(lon)")
        }
    }
}

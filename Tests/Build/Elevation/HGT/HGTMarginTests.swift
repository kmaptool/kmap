import XCTest

@testable import kmap

final class HGTMarginTests: XCTestCase {
    /// The first sample is `offset` arc-seconds inside the north-west corner. The steps are in
    /// arc-seconds.
    private func margin(
        _ grid: HGTGrid = .oneArcSecond,
        _ cell: DegreeCell = cell(44, 33),
        lonStep: Double = 1,
        latStep: Double = 1,
        offset: Double = 0
    ) throws -> HGTMargin {
        let second = 1.0 / 3600
        let file = TIFFBuilder.file { _ in
            [
                TIFFBuilder.double(.modelPixelScale, [lonStep * second, latStep * second, 0]),
                TIFFBuilder.double(
                    .modelTiepoint,
                    [0, 0, 0, Double(cell.lon) + offset * second, Double(cell.lat + 1) - offset * second, 0]
                ),
                TIFFBuilder.short(.geoKeyDirectory, 1, 1, 0, 1, 1025, 0, 1, 2)
            ]
        }
        let tags = try GeoTIFFTags(file, order: try XCTUnwrap(TIFFOrder(opening: file)))
        let lattice = try XCTUnwrap(ArcLattice(try GeoTIFFPlacement(tags)))
        return HGTMargin(
            LatticeGaps(lattice, columns: Int(3600 / lonStep), rows: Int(3600 / latStep), in: cell),
            grid
        )
    }

    func testARasterFromItsCornerLacksTheSouthAndTheEast() throws {
        XCTAssertEqual(try margin(), HGTMargin(west: 0, east: 1, north: 0, south: 1))
        XCTAssertEqual(
            try margin(.threeArcSeconds, cell(-9, -140), lonStep: 3, latStep: 3),
            HGTMargin(west: 0, east: 1, north: 0, south: 1)
        )
    }

    /// Copernicus widens its longitude step to the north.
    func testAWideStepLeavesMoreColumns() throws {
        for (step, east) in [(1.5, 2), (2, 2), (3, 3), (5, 5), (10, 10)] {
            XCTAssertEqual(try margin(lonStep: step).east, east, "\(step)")
        }
        XCTAssertEqual(try margin(.threeArcSeconds, lonStep: 4.5, latStep: 3).east, 2)
    }

    func testARasterOfAreasLacksEveryEdge() throws {
        XCTAssertEqual(try margin(offset: 0.5), HGTMargin(west: 1, east: 1, north: 1, south: 1))
    }
}

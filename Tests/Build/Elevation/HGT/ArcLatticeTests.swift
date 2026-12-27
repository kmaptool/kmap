import XCTest

@testable import kmap

final class ArcLatticeTests: XCTestCase {
    private func lattice(lon: Double, lat: Double, step: Double = 1) throws -> ArcLattice? {
        let file = TIFFBuilder.file { _ in
            [
                TIFFBuilder.double(.modelPixelScale, [step / 3600, step / 3600, 0]),
                TIFFBuilder.double(.modelTiepoint, [0, 0, 0, lon, lat, 0]),
                // The point is the first sample itself.
                TIFFBuilder.short(.geoKeyDirectory, 1, 1, 0, 1, 1025, 0, 1, 2)
            ]
        }
        return ArcLattice(
            try GeoTIFFPlacement(try GeoTIFFTags(file, order: try XCTUnwrap(TIFFOrder(opening: file))))
        )
    }

    /// The first sample may be a step inside the cell, and any way outside.
    func testALatticeIsTurnedToTheCell() throws {
        let second = 1.0 / 3600
        func origin(_ lon: Double, _ cell: DegreeCell) throws -> Int? {
            try lattice(lon: lon, lat: 45)?.turned(to: cell).originLon
        }
        XCTAssertEqual(try origin(33, cell(44, 33)), 33 * ArcLattice.perDegree)
        XCTAssertEqual(try origin(180 + second, cell(44, -180)), -180 * ArcLattice.perDegree + 1000)
        XCTAssertEqual(try origin(-181, cell(44, 179)), 179 * ArcLattice.perDegree)
        XCTAssertEqual(try origin(-180, cell(44, 170)), -180 * ArcLattice.perDegree)
        XCTAssertEqual(try origin(33 + 2 * second, cell(44, 33)), (33 - 360) * ArcLattice.perDegree + 2000)
    }

    func testAStepOfAThousandthIsTheLeast() throws {
        XCTAssertEqual(try lattice(lon: 33, lat: 45, step: 1.001)?.stepLon, 1001)
        XCTAssertNil(try lattice(lon: 33, lat: 45, step: 1.0005))
    }

    func testARasterGoesOnOnlyOnItsOwnRows() throws {
        let west = try XCTUnwrap(lattice(lon: 33, lat: 45))
        XCTAssertTrue(west.goes(on: try XCTUnwrap(lattice(lon: 34, lat: 45)), after: 3600))
        XCTAssertFalse(west.goes(on: try XCTUnwrap(lattice(lon: 34, lat: 44)), after: 3600))
        XCTAssertFalse(west.goes(on: try XCTUnwrap(lattice(lon: 34, lat: 45)), after: 3599))
    }
}

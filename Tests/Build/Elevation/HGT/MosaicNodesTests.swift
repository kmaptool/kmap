import XCTest

@testable import kmap

final class MosaicNodesTests: MosaicTestCase {
    private func nodes(_ rasters: URL..., of cell: DegreeCell) -> MosaicNodes {
        MosaicNodes(
            ElevationMosaic { cell in rasters.first { $0.lastPathComponent == "\(cell.name).tif" } },
            cell: cell
        )
    }

    func testOpenSeaHasNoHeights() {
        let nodes = nodes(of: cell(44, 33))
        XCTAssertNil(nodes.height(south: 0, east: 0))
    }

    func testANodeOnASampleIsThatSample() throws {
        let nodes = nodes(try raster(cell(44, 33)) { row, column in Float(row * 100 + column) }, of: cell(44, 33))
        XCTAssertEqual(nodes.height(south: 0, east: 0), 0)
        XCTAssertEqual(nodes.height(south: 0, east: 3), 3)
        XCTAssertEqual(nodes.height(south: 2, east: 1), 201)
    }

    /// Above 50 deg Copernicus is sampled every 1.5 arc-seconds.
    func testANodeBetweenSamplesIsBetweenTheirHeights() throws {
        let heights: [Float] = [100, 200, 300, 0, 0, 0, 0, 0, 0]
        let raster = try raster(cell(55, 33), width: 3, height: 3, lonStep: 2, latStep: 2) { heights[$0 * 3 + $1] }
        let nodes = nodes(raster, of: cell(55, 33))
        XCTAssertEqual((0..<3).map { nodes.height(south: 0, east: $0) }, [100, 150, 200])
        XCTAssertEqual(nodes.height(south: 1, east: 0), 50)
    }

    func testTheSouthAndEastEdgesAreOfTheNeighbours() throws {
        let nodes = nodes(
            try raster(cell(44, 33)) { _, _ in 500 },
            try raster(cell(43, 33)) { _, _ in 900 },
            try raster(cell(44, 34)) { _, _ in 700 },
            try raster(cell(43, 34)) { _, _ in 111 },
            of: cell(44, 33)
        )
        XCTAssertEqual(nodes.height(south: 0, east: 0), 500)
        XCTAssertEqual(nodes.height(south: 3600, east: 0), 900)
        XCTAssertEqual(nodes.height(south: 0, east: 3600), 700)
        XCTAssertEqual(nodes.height(south: 3600, east: 3600), 111)
    }

    /// Its samples are in other columns.
    func testARasterOfAnotherStepIsNotReadAcrossTheEdge() throws {
        let here = try raster(cell(55, 33), width: 1800, lonStep: 2) { _, _ in 500 }
        let same = try raster(cell(55, 34), lonStep: 2) { _, _ in 700 }
        XCTAssertEqual(nodes(here, same, of: cell(55, 33)).height(south: 0, east: 3599), 600)
        let other = try raster(cell(55, 34), lonStep: 1) { _, _ in 700 }
        XCTAssertNil(nodes(here, other, of: cell(55, 33)).height(south: 0, east: 3599))
    }

    func testTheEastEdgeOf179IsAcross180() throws {
        let here = try raster(cell(44, 179)) { _, _ in 500 }, across = try raster(cell(44, -180)) { _, _ in 700 }
        XCTAssertEqual(nodes(here, across, of: cell(44, 179)).height(south: 0, east: 3600), 700)
    }
}

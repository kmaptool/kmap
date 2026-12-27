import XCTest

@testable import kmap

final class ElevationMosaicTests: MosaicTestCase {
    func testARasterIsLookedUpOnce() throws {
        var asked: [DegreeCell] = []
        let url = try raster(cell(44, 33)) { _, _ in 1 }
        let mosaic = ElevationMosaic {
            asked.append($0)
            return $0 == cell(44, 33) ? url : nil
        }
        for _ in 0..<2 {
            XCTAssertNotNil(mosaic.tile(cell(44, 33)))
            XCTAssertNil(mosaic.tile(cell(10, 10)))
        }
        XCTAssertEqual(asked, [cell(44, 33), cell(10, 10)], "an absent one too")
        XCTAssertNil(mosaic.failure(cell(10, 10)), "it is sea")
    }

    func testWhyARasterDidNotOpenIsKept() throws {
        let broken = folder.appendingPathComponent("N44E033.tif")
        try FileTools.write("<html>not a tiff</html>", to: broken)
        let mosaic = mosaic(broken)
        XCTAssertNil(mosaic.tile(cell(44, 33)))
        guard case GeoTIFFTrouble.notTIFF? = mosaic.failure(cell(44, 33)) else { return XCTFail("no failure") }
    }

    /// Not tried again: each node would unpack the strip once more.
    func testARasterThatDoesNotDecodeIsDropped() throws {
        let mosaic = mosaic(try wholeRaster(cell(44, 33), of: 0x43, broken: 2)), here = cell(44, 33)
        XCTAssertEqual(try XCTUnwrap(mosaic.read(here) { try $0.height(row: 0, column: 0) }), 195, accuracy: 0.5)
        XCTAssertNil(mosaic.failure(here))
        XCTAssertNil(mosaic.read(here) { try $0.height(row: 1800, column: 0) })
        guard case GeoTIFFTrouble.truncated? = mosaic.failure(here) else { return XCTFail("no failure") }
        XCTAssertNil(mosaic.tile(here))
    }

    func testARasterOffTheGridIsRefused() throws {
        let mosaic = mosaic(try raster(cell(44, 33), lonStep: 1.0004) { _, _ in 1 })
        XCTAssertNil(mosaic.tile(cell(44, 33)))
        XCTAssertEqual(
            mosaic.failure(cell(44, 33)).map { "\($0)" },
            "unsupported GeoTIFF: samples not on a 0.001 arc-second grid"
        )
    }
}

import XCTest

@testable import kmap

final class CopernicusDEMTests: XCTestCase {
    func testTheBucketURLCarriesTheCornerInTheBucketsOwnSpelling() {
        XCTAssertEqual(
            CopernicusDEM.glo30.tileURL(cell(44, 34))?.absoluteString,
            "https://copernicus-dem-30m.s3.amazonaws.com/"
                + "Copernicus_DSM_COG_10_N44_00_E034_00_DEM/"
                + "Copernicus_DSM_COG_10_N44_00_E034_00_DEM.tif"
        )
    }

    func testTheURLIsRightBelowTheEquatorAndWestOfGreenwich() {
        let south = CopernicusDEM.glo30.tileURL(cell(-34, -71))?.absoluteString ?? ""
        XCTAssertTrue(south.contains("Copernicus_DSM_COG_10_S34_00_W071_00_DEM"), south)
        let meridian = CopernicusDEM.glo30.tileURL(cell(0, 0))?.absoluteString ?? ""
        XCTAssertTrue(meridian.contains("Copernicus_DSM_COG_10_N00_00_E000_00_DEM"), meridian)
    }

    func testTheCachedTileSitsUnderTheSourcesOwnDirectoryWithAnHgtExtension() {
        // The DEM layer ranks the sources by the digit in the name.
        XCTAssertEqual(CopernicusDEM.glo30.directoryName, "COP1")
        let url = CopernicusDEM.glo30.cachedTile(cell(-34, -71))
        XCTAssertEqual(url.lastPathComponent, "S34W071.hgt")
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "COP1")
    }

    func testTheDownloadedTifLivesInTheCacheNotTheWorkArea() {
        // Outside the work folder, which is removed after a build: the next one skips finished
        // downloads.
        let tif = CopernicusDEM.glo30.downloadedTif(cell(44, 34))
        XCTAssertEqual(tif.lastPathComponent, "N44E034.tif")
        XCTAssertTrue(
            tif.path.hasPrefix(Paths.cache.path),
            "the tif cache must survive the build's own cleanup"
        )
        XCTAssertFalse(
            tif.path.contains("/work/"),
            "a work path is deleted with the build, and the resume with it"
        )
        XCTAssertEqual(CopernicusDEM.glo30.tifCacheDirectory.lastPathComponent, "copernicus-tif")
    }

    func testTheTwoResolutionsNeverShareAShelf() {
        // A 90 m tif under a 30 m name would convert wrongly, and a COP3 `.hgt` under COP1 would go
        // ahead of finer ones.
        let g30 = CopernicusDEM.glo30, g90 = CopernicusDEM.glo90
        XCTAssertNotEqual(g30.cacheDirectory, g90.cacheDirectory)
        XCTAssertNotEqual(g30.tifCacheDirectory, g90.tifCacheDirectory)
        XCTAssertEqual(g30.directoryName, "COP1")
        XCTAssertEqual(g90.directoryName, "COP3", "the 3 is load-bearing for source ranking")
        XCTAssertEqual(g30.grid, .oneArcSecond)
        XCTAssertEqual(g90.grid, .threeArcSeconds)
    }

    func testTheNinetyMetreBucketAndNamingAreTheirOwn() throws {
        let url = try XCTUnwrap(CopernicusDEM.glo90.tileURL(cell(62, -7)))
        XCTAssertEqual(
            url.absoluteString,
            "https://copernicus-dem-90m.s3.amazonaws.com/"
                + "Copernicus_DSM_COG_30_N62_00_W007_00_DEM/"
                + "Copernicus_DSM_COG_30_N62_00_W007_00_DEM.tif"
        )
        let old = try XCTUnwrap(CopernicusDEM.glo30.tileURL(cell(44, 34)))
        XCTAssertTrue(old.absoluteString.contains("copernicus-dem-30m"))
        XCTAssertTrue(old.absoluteString.contains("COG_10_N44_00_E034_00"))
    }

    func testTheTileListHasLinesEndedByCRLF() {
        let text =
            "Copernicus_DSM_COG_10_N44_00_E034_00_DEM\r\n"
            + "Copernicus_DSM_COG_10_S09_00_W140_00_DEM\r\n"
            + "not-a-stem\r\n"
        let cells = CopernicusDEM.glo30.parseTileList(text)
        XCTAssertEqual(cells, [cell(44, 34), cell(-9, -140)])
    }

    func testAListIsWholeWithTheEndOfItsLastLine() {
        let source = CopernicusDEM.glo30, line = "Copernicus_DSM_COG_10_N44_00_E034_00_DEM"
        XCTAssertTrue(source.isWholeTileList(Data("\(line)\r\n\(line)\r\n".utf8)))
        XCTAssertFalse(source.isWholeTileList(Data("\(line)\r\n\(line)".utf8)))
        XCTAssertFalse(source.isWholeTileList(Data()))
    }
}

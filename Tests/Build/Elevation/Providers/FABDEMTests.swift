import XCTest

@testable import kmap

final class FABDEMTests: XCTestCase {
    func testItKeepsItsOwnShelvesAndRanksAsOneArcSecond() {
        let fab = FABDEM.v12
        XCTAssertEqual(fab.directoryName, "FAB1", "the 1 is load-bearing for source ranking")
        XCTAssertEqual(fab.grid, .oneArcSecond)
        for other in [CopernicusDEM.glo30, .glo90] {
            XCTAssertNotEqual(fab.cacheDirectory, other.cacheDirectory)
            XCTAssertNotEqual(fab.tifCacheDirectory, other.tifCacheDirectory)
            XCTAssertNotEqual(fab.tileListCacheName, other.tileListCacheName)
        }
    }

    func testATileIsFoundInTheTenDegreeFolderNamedByItsCorners() throws {
        let url = try XCTUnwrap(FABDEM.v12.tileURL(cell(43, 41)))
        XCTAssertEqual(
            url.absoluteString,
            "https://huggingface.co/buckets/links-ads/fabdem/resolve/tiles/"
                + "N40E040-N50E050_FABDEM_V1-2/N43E041_FABDEM_V1-2.tif"
        )
        // South and west round away from 0, and the last column ends at W180, as in the archive.
        XCTAssertEqual(FABDEM.folder(of: cell(-5, -65)), "S10W070-N00W060")
        XCTAssertEqual(FABDEM.folder(of: cell(0, 0)), "N00E000-N10E010")
        XCTAssertEqual(FABDEM.folder(of: cell(-55, -69)), "S60W070-S50W060")
        XCTAssertEqual(FABDEM.folder(of: cell(71, 178)), "N70E170-N80W180")
        XCTAssertEqual(FABDEM.folder(of: cell(65, -180)), "N60W180-N70W170")
    }

    func testTheIndexYieldsCellNamesAndSkipsItsPaddedSpelling() {
        // As in the real index: file_name has a latitude of 3 digits, the other 2 fields have the
        // name of the cell.
        let text = """
            { "type": "Feature", "properties": { "tile_name": "N079W106", \
            "file_name": "N079W106_FABDEM_V1-2.tif", \
            "zipfile_name": "N70W110-N80W100_FABDEM_V1-2.zip", \
            "href": "https://example.org/tiles/N70W110-N80W100_FABDEM_V1-2/N79W106_FABDEM_V1-2.tif", \
            "file_name_corrected": "N79W106_FABDEM_V1-2.tif" } },
            { "properties": { "file_name_corrected": "S09W140_FABDEM_V1-2.tif" } }
            """
        XCTAssertEqual(FABDEM.v12.parseTileList(text), [cell(79, -106), cell(-9, -140)])
    }

    func testAListIsWholeAsJSON() {
        let list =
            "{\"features\":[{\"file_name\":\"N44E034_FABDEM_V1-2.tif\"},{\"file_name\":\"N44E035_FABDEM_V1-2.tif\"}]}"
        XCTAssertTrue(FABDEM.v12.isWholeTileList(Data(list.utf8)))
        XCTAssertFalse(FABDEM.v12.isWholeTileList(Data(list.dropLast(2).utf8)))
    }

    /// As of a proxy that refuses everything.
    func testARefusalIsNotSea() {
        for (code, isSea) in [(404, true), (403, false), (500, false)] {
            let error = DownloadError.badStatus(code)
            XCTAssertEqual(FABDEM.v12.isAbsent(error), isSea, "\(code)")
            XCTAssertEqual(CopernicusDEM.glo30.isAbsent(error), isSea, "\(code)")
        }
    }
}

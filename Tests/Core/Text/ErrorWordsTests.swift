import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class ErrorWordsTests: XCTestCase {
    func testAnErrorIsReportedInTheWordsWrittenForIt() {
        XCTAssertEqual(ErrorWords.of(GeoTIFFTrouble.notTIFF), "not a TIFF file")
        XCTAssertEqual(
            ErrorWords.of(ViewfinderTrouble.notCovered(cell(44, 34))),
            "N44E034 is outside every Viewfinder zone"
        )
    }

    func testASystemErrorIsNotDumpedWithItsAddress() {
        let missing = URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString).pbf")
        do {
            _ = try Data(contentsOf: missing)
            XCTFail("the file does not exist")
        } catch {
            let said = ErrorWords.of(error)
            XCTAssertFalse(said.contains("0x"), said)
            XCTAssertFalse(said.contains("UserInfo"), said)
            XCTAssertFalse(said.isEmpty)
        }
    }

    func testANetworkOrPOSIXErrorIsReportedInItsWords() {
        let offline = ErrorWords.of(URLError(.notConnectedToInternet))
        XCTAssertFalse(offline.contains("URLError(") || offline.contains("_nsError"), offline)
        XCTAssertFalse(offline.contains("0x"), offline)
        XCTAssertFalse(offline.isEmpty)
        let missing = ErrorWords.of(POSIXError(.ENOENT))
        XCTAssertFalse(missing.contains("POSIXError("), missing)
        XCTAssertFalse(missing.isEmpty)
        // An error without a description is named by its case.
        enum Broken: Error { case seam }
        XCTAssertEqual(ErrorWords.of(Broken.seam), "seam")
    }

    func testASystemErrorKeepsTheFileOrAddressItWasAbout() {
        let missing = ErrorWords.of(CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "/maps/x.osm.pbf"]))
        XCTAssertTrue(missing.contains("/maps/x.osm.pbf"), missing)
        XCTAssertFalse(missing.contains("UserInfo"), missing)
        let address = URL(string: "https://download.geofabrik.de/x.osm.pbf")!
        let offline = ErrorWords.of(
            URLError(.notConnectedToInternet, userInfo: [NSURLErrorFailingURLErrorKey: address])
        )
        XCTAssertTrue(offline.contains(address.absoluteString), offline)
        let named = ErrorWords.of(
            CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "x", NSLocalizedDescriptionKey: "x is gone"])
        )
        XCTAssertEqual(named, "x is gone")
    }

    func testAnUnknownCauseIsSaidByTheErrorBelow() {
        func said(_ code: CocoaError.Code) -> String {
            let below = NSError(domain: NSPOSIXErrorDomain, code: Int(EFBIG))
            return ErrorWords.of(
                CocoaError(code, userInfo: [NSUnderlyingErrorKey: below, NSFilePathErrorKey: "/maps/x.osm.pbf"])
            )
        }
        for code in [CocoaError.fileWriteUnknown, .fileReadUnknown] {
            XCTAssertTrue(said(code).contains(ErrorWords.of(POSIXError(.EFBIG))), said(code))
            XCTAssertTrue(said(code).hasSuffix("(/maps/x.osm.pbf)"), said(code))
        }
        XCTAssertFalse(said(.fileWriteOutOfSpace).contains(ErrorWords.of(POSIXError(.EFBIG))))
    }

    func testAFileAddressIsNamedByItsPathAndADecodingErrorKeepsItsDetail() {
        let file = URL(fileURLWithPath: "/Users/Кирилл/maps/x.osm.pbf")
        let gone = ErrorWords.of(CocoaError(.fileNoSuchFile, userInfo: [NSURLErrorKey: file]))
        XCTAssertTrue(gone.contains("/Users/Кирилл/maps/x.osm.pbf"), gone)
        XCTAssertFalse(gone.contains("%D0"), gone)
        struct Settings: Decodable { let heap: Int }
        do {
            _ = try JSONDecoder().decode(Settings.self, from: Data(#"{"heap": "lots"}"#.utf8))
            XCTFail("not a number")
        } catch {
            XCTAssertTrue(ErrorWords.of(error).contains("heap"), ErrorWords.of(error))
        }
    }
}

import XCTest

@testable import kmap

final class ExtractLandingTests: XCTestCase {
    private var landing: ExtractLanding!

    override func setUpWithError() throws {
        let source = try XCTUnwrap(URL(string: "http://127.0.0.1:9/x.osm.pbf"))
        landing = ExtractLanding(
            source: source,
            destination: try scratchFolder().appendingPathComponent("x.osm.pbf"),
            checksumURL: nil,
            hash: { try String(contentsOf: $0, encoding: .utf8) }
        )
        try FileTools.write("old", to: landing.destination)
        CacheStamp(size: 3, lastModified: nil, md5: "old").write(besides: landing.destination)
    }

    /// The stamp is of the copy before.
    func testTheNewCopyTakesThePlaceAndTheStampGoes() throws {
        try FileTools.write("new", to: landing.file)
        let suspect = landing.destination.appendingPathExtension("suspect")
        try FileTools.write("damaged", to: suspect)
        try landing.settle()
        XCTAssertFalse(FileTools.exists(suspect))
        XCTAssertEqual(try String(contentsOf: landing.destination, encoding: .utf8), "new")
        XCTAssertNil(CacheStamp.read(besides: landing.destination))
        XCTAssertFalse(FileTools.exists(landing.file))
    }

    func testTheOldCopyStaysWhereTheNewOneDoesNotCome() throws {
        XCTAssertThrowsError(try landing.settle(), "there is none")
        XCTAssertEqual(try String(contentsOf: landing.destination, encoding: .utf8), "old")
        XCTAssertNotNil(CacheStamp.read(besides: landing.destination))
    }

    /// With a part beside it the file is of a download that goes on.
    func testAWholeDownloadHasNoParts() throws {
        try FileTools.write("new", to: landing.file)
        XCTAssertTrue(try landing.isWhole("new"))
        XCTAssertFalse(try landing.isWhole("other"))
        XCTAssertFalse(try landing.isWhole(nil))
        for name in ["part3", "joined"] {
            let part = landing.file.appendingPathExtension(name)
            try FileTools.write("", to: part)
            XCTAssertFalse(try landing.isWhole("new"), name)
            FileTools.removeIfPresent(part)
        }
    }
}

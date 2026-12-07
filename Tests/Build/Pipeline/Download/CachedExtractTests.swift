import XCTest

@testable import kmap

final class CachedExtractTests: XCTestCase {
    private let older = "Mon, 05 Oct 2026 20:00:00 GMT"
    private let newer = "Tue, 06 Oct 2026 20:00:00 GMT"

    func testACopyIsCurrentWhileTheServerOffersExactlyIt() throws {
        let copy = try cached(100, stampedFor: 100, older)
        XCTAssertTrue(copy.isCurrent(offered(100, older)))
        XCTAssertFalse(copy.isCurrent(offered(100, newer)))
        XCTAssertFalse(copy.isCurrent(offered(101, older)))
        XCTAssertFalse(copy.isCurrent(nil))
        XCTAssertFalse(try cached(90, stampedFor: 100, older).isCurrent(offered(100, older)), "cut short")
    }

    func testACopyNewerThanTheOfferSaysBothDates() throws {
        let copy = try cached(100, stampedFor: 100, newer)
        XCTAssertEqual(copy.newer(than: offered(90, older))?.cached, newer)
        XCTAssertEqual(copy.newer(than: offered(90, older))?.offered, older)
        XCTAssertNil(copy.newer(than: offered(100, newer)))
        XCTAssertNil(copy.newer(than: nil))
        XCTAssertNil(try cached(90, stampedFor: 100, newer).newer(than: offered(90, older)), "cut short")
    }

    func testACopyWithAnotherStampIsAnother() throws {
        let copy = try cached(100, stampedFor: 100, newer), before = copy.identity
        XCTAssertEqual(copy.identity, before)
        SuspectExtract.undate(copy.url, copy.stamp)
        XCTAssertNotEqual(copy.identity, before)
    }

    private func cached(_ bytes: Int, stampedFor size: Int64, _ modified: String?) throws -> CachedExtract {
        let url = try scratchFolder().appendingPathComponent("extract.osm.pbf")
        try FileTools.write(Data(count: bytes), to: url)
        CacheStamp(size: size, lastModified: modified, md5: nil).write(besides: url)
        return CachedExtract(url: url)
    }

    private func offered(_ size: Int64, _ modified: String) -> Downloader.RemoteInfo {
        Downloader.RemoteInfo(
            finalURL: URL(fileURLWithPath: "/"),
            size: size,
            acceptsRanges: true,
            lastModified: modified
        )
    }
}

import XCTest

@testable import kmap

final class SuspectExtractTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws { directory = try scratchFolder() }

    func testACopyPutAsideIsSettled() throws {
        let alone = directory.appendingPathComponent("alone.osm.pbf")
        try FileTools.write(Data("kept".utf8), to: alone.appendingPathExtension("suspect"))
        CacheStamp(size: 4, lastModified: "Mon, 05 Oct 2026 00:00:00 GMT", md5: "abc").write(besides: alone)
        try FileTools.move(CacheStamp.url(for: alone), to: SuspectExtract.keptStamp(besides: alone))
        SuspectExtract.settle(besides: alone)
        XCTAssertEqual(try Data(contentsOf: alone), Data("kept".utf8))
        XCTAssertEqual(CacheStamp.read(besides: alone), CacheStamp(size: 4, lastModified: nil, md5: "abc"))
        XCTAssertFalse(FileTools.exists(alone.appendingPathExtension("suspect")))
        XCTAssertFalse(FileTools.exists(SuspectExtract.keptStamp(besides: alone)))

        let fresh = directory.appendingPathComponent("fresh.osm.pbf")
        try FileTools.write(Data("new".utf8), to: fresh)
        try FileTools.write(Data("new stamp".utf8), to: CacheStamp.url(for: fresh))
        try FileTools.write(Data("old".utf8), to: fresh.appendingPathExtension("suspect"))
        try FileTools.write(Data("old stamp".utf8), to: SuspectExtract.keptStamp(besides: fresh))
        SuspectExtract.settle(besides: fresh)
        XCTAssertEqual(try Data(contentsOf: fresh), Data("new".utf8))
        XCTAssertEqual(try Data(contentsOf: CacheStamp.url(for: fresh)), Data("new stamp".utf8))
        XCTAssertFalse(FileTools.exists(fresh.appendingPathExtension("suspect")))
        XCTAssertFalse(FileTools.exists(SuspectExtract.keptStamp(besides: fresh)))
    }

    func testADamagedCopyGoesAsideWithItsStamp() throws {
        let extract = directory.appendingPathComponent("aside.osm.pbf")
        try FileTools.write(Data("bad".utf8), to: extract)
        CacheStamp(size: 3, lastModified: "x", md5: "abc").write(besides: extract)
        let kept = try XCTUnwrap(SuspectExtract.putAside(extract))
        XCTAssertEqual(kept, extract.appendingPathExtension("suspect"))
        XCTAssertFalse(FileTools.exists(extract))
        XCTAssertFalse(FileTools.exists(CacheStamp.url(for: extract)))
        XCTAssertEqual(CacheStamp.read(at: SuspectExtract.keptStamp(besides: extract))?.md5, "abc")
    }

    /// One that cannot be read leaves a marker.
    func testAnyStampBesideACopyPutBackStopsVouching() throws {
        let stray = directory.appendingPathComponent("stray.osm.pbf")
        try FileTools.write(Data("kept".utf8), to: stray.appendingPathExtension("suspect"))
        CacheStamp(size: 4, lastModified: "Mon, 05 Oct 2026 00:00:00 GMT", md5: "abc").write(besides: stray)
        SuspectExtract.settle(besides: stray)
        XCTAssertEqual(CacheStamp.read(besides: stray), CacheStamp(size: 4, lastModified: nil, md5: "abc"))

        let unreadable = directory.appendingPathComponent("unreadable.osm.pbf")
        try FileTools.write(Data("kept".utf8), to: unreadable.appendingPathExtension("suspect"))
        try FileTools.write(Data("not json".utf8), to: SuspectExtract.keptStamp(besides: unreadable))
        SuspectExtract.settle(besides: unreadable)
        XCTAssertEqual(CacheStamp.read(besides: unreadable), CacheStamp(size: -1, lastModified: nil, md5: nil))
        XCTAssertFalse(FileTools.exists(SuspectExtract.keptStamp(besides: unreadable)))
    }

    /// Another kmap would meet it half moved.
    func testSettlingWaitsForAPutAsideUnderWay() throws {
        let extract = directory.appendingPathComponent("extract.osm.pbf")
        Paths.ensure(Paths.locks)
        try FileTools.write(Data("old".utf8), to: extract.appendingPathExtension("suspect"))
        CacheStamp(size: 3, lastModified: "Mon, 05 Oct 2026 00:00:00 GMT", md5: "x").write(besides: extract)
        let name = "suspect-\(FileTools.slugify(extract.lastPathComponent)).lock"
        var held = HeldLock(trying: Paths.locks.appendingPathComponent(name))
        XCTAssertEqual(held?.isHeld, true)
        let settled = expectation(description: "settled")
        DispatchQueue.global().async {
            SuspectExtract.settle(besides: extract)
            settled.fulfill()
        }
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertFalse(FileTools.exists(extract), "settled while the copy was being put aside")
        held = nil
        wait(for: [settled], timeout: 10)
        XCTAssertTrue(FileTools.exists(extract))
        XCTAssertNil(CacheStamp.read(besides: extract)?.lastModified)
    }

    private func cachedExtract(_ name: String, stamped: Bool = true) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileTools.write(Data(repeating: 7, count: 4096), to: url)
        CacheStamp(
            size: 4096,
            lastModified: "then",
            md5: stamped ? try Downloader.md5(of: url) : nil
        ).write(besides: url)
        return url
    }
}

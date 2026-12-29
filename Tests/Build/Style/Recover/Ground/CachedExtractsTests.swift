import XCTest

@testable import kmap

final class CachedExtractsTests: GroundTestCase {
    func testACachedRegionIsReadByItsOutline() throws {
        try cache("coastal")
        try cache("inland")
        // Mostly east of the coastal region, 1 part in 20 on it.
        let ground = drawn([[36.5, 44.5, 37, 46], [40, 44, 44, 49]])
        let mine = ["coastal.osm.pbf", "inland.osm.pbf"]
        let read = CachedExtracts(index: try index()).extracts(drawnOn: ground)
            .filter { mine.contains($0.file.lastPathComponent) }
        XCTAssertEqual(read.map(\.file.lastPathComponent), ["coastal.osm.pbf"])
        XCTAssertEqual(read.first?.outline?.id, "coastal")
        let held = CachedExtracts(index: try index()).grounds().filter {
            mine.contains($0.file.lastPathComponent)
        }
        XCTAssertEqual(held.map(\.known), [true, true])
    }

    func testACachedFileTheIndexDoesNotKnowGoesByItsBox() throws {
        let name = "zz-own-\(UUID().uuidString.prefix(8)).osm.pbf"
        let extract = Paths.pbfCache.appendingPathComponent(name)
        addTeardownBlock { FileTools.removeIfPresent(extract) }
        Folders.ensure(Paths.pbfCache)
        let writer = try PBFWriter(to: extract)
        writer.header(bbox: BBox(minLon: 100, minLat: 10, maxLon: 103, maxLat: 12))
        try writer.finish()
        let held = try XCTUnwrap(
            CachedExtracts(index: try index()).grounds().first { $0.file.lastPathComponent == name }
        )
        XCTAssertFalse(held.known)
        XCTAssertEqual(held.ground.bbox.minLon, 100, accuracy: 1e-6)
        XCTAssertEqual(held.ground.bbox.maxLat, 12, accuracy: 1e-6)
        let on = CachedExtracts(index: try index()).extracts(drawnOn: drawn([[100.5, 10.5, 102.5, 11.5]]))
        XCTAssertEqual(on.filter { $0.file.lastPathComponent == name }.count, 1)
        XCTAssertNil(on.first { $0.file.lastPathComponent == name }?.outline, "a box is no outline")
        let off = CachedExtracts(index: try index()).extracts(drawnOn: drawn([[33, 44.3, 36.6, 46.2]]))
        XCTAssertFalse(off.contains { $0.file.lastPathComponent == name })
        // A corner of the map with almost nothing drawn.
        let edge = DrawnGround(
            spots: [
                .init(box: box([100.5, 10.5, 102.5, 11.5]), weight: 1), .init(box: box([90, 10, 92, 11]), weight: 1000)
            ],
            tiles: [box([100.5, 10.5, 102.5, 11.5]), box([90, 10, 92, 11])]
        )
        XCTAssertFalse(
            CachedExtracts(index: try index()).extracts(drawnOn: edge).contains { $0.file.lastPathComponent == name }
        )
    }

    func testAFileThatDoesNotReadIsNoExtract() throws {
        try cache("coastal", readable: false)
        let held = CachedExtracts(index: try index()).grounds()
        XCTAssertFalse(held.contains { $0.file.lastPathComponent == "coastal.osm.pbf" })
        XCTAssertEqual(try read(drawn([[33, 44.3, 36.6, 46.2]])), ["coastal"], "still ground to download")
    }

    func testARegionIsCachedOnceItsExtractIsWhereABuildLooks() throws {
        let region = Region(
            id: "test/cached-\(UUID().uuidString.prefix(8))",
            name: "Cached",
            parentID: nil,
            pbfURL: nil,
            bbox: .empty,
            boxes: []
        )
        let extract = CachedExtracts.destination(for: region)
        addTeardownBlock { FileTools.removeIfPresent(extract) }
        XCTAssertFalse(CachedExtracts.holds(region))
        Folders.ensure(extract.deletingLastPathComponent())
        try FileTools.write(Data([1]), to: extract)
        XCTAssertFalse(CachedExtracts.holds(region), "damaged")
        let writer = try PBFWriter(to: extract)
        writer.header()
        try writer.finish()
        XCTAssertTrue(CachedExtracts.holds(region))
    }

    func testTheDownloadLandsWhereABuildLooks() throws {
        let coastal = try XCTUnwrap(index().region("coastal"))
        XCTAssertEqual(CachedExtracts.destination(for: coastal).lastPathComponent, "coastal.osm.pbf")
        XCTAssertEqual(CachedExtracts.destination(for: coastal).deletingLastPathComponent(), Paths.pbfCache)
    }

    /// Both use 1 file of the cache and 1 lock.
    func testTheOfferFetchesIntoTheSameCacheFileABuildDoes() {
        let region = Region(id: "europe/monaco", name: "Monaco", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        XCTAssertEqual(CachedExtracts.destination(for: region), Paths.cachedExtract(forRegion: region.id))
    }
}

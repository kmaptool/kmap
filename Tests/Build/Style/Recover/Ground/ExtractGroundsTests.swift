import XCTest

@testable import kmap

final class ExtractGroundsTests: GroundTestCase {
    private let frame = BBox(minLon: 20, minLat: 54, maxLon: 23, maxLat: 56)

    func testTheHeaderBoxIsCutToTheFrameAndHeldUnderTheFileName() throws {
        let url = try extract("west.osm.pbf", header: [19, 54.5, 21, 55])
        let out = try measured([(url, nil)])
        XCTAssertFalse(out.wholeFrame)
        XCTAssertEqual(out.grounds.count, 1)
        assertGround(out.grounds[0], [20, 54.5, 21, 55])
        XCTAssertEqual(out.holders.map(\.id), ["west.osm.pbf"])
        assertBox(out.holders[0].bbox, [20, 54.5, 21, 55])
    }

    func testAnExtractWithItsRegionIsCutToTheOutlineAndHeldAsThatRegion() throws {
        let region = try XCTUnwrap(index().region("exclave"))
        let url = try extract("exclave.osm.pbf", header: [19.41, 54.32, 22.89, 55.39])
        let out = try measured([(url, region)])
        XCTAssertEqual(out.grounds.count, 1)
        XCTAssertEqual(out.grounds[0].outline?.id, "exclave")
        XCTAssertEqual(out.holders.map(\.id), ["exclave"])
    }

    func testAHeaderWithNoBoxIsMeasuredFromTheNodesAndSaysSo() throws {
        let url = try extract("bare.osm.pbf", nodes: [(54.2, 20.5), (55.5, 21.5)])
        let log = Log()
        let out = try measured([(url, nil)], log: log)
        assertGround(out.grounds[0], [20.5, 54.2, 21.5, 55.5])
        XCTAssertTrue(log.snapshot().contains { $0.text.contains("reading its nodes") })
    }

    func testAnExtractWithNoBoxAndNoNodesCoversNoGround() throws {
        let url = try extract("empty.osm.pbf")
        let out = try measured([(url, nil)])
        XCTAssertTrue(out.grounds.isEmpty)
        XCTAssertTrue(out.holders.isEmpty)
        XCTAssertFalse(out.wholeFrame)
    }

    func testAnExtractThatCannotBeReadSearchesTheWholeFrame() throws {
        let url = directory.appendingPathComponent("broken.osm.pbf")
        try FileTools.write(Data([1, 2, 3, 4, 5, 6, 7, 8]), to: url)
        let out = try measured([(url, nil)])
        XCTAssertTrue(out.wholeFrame)
        XCTAssertEqual(out.grounds.count, 1)
        assertGround(out.grounds[0], [20, 54, 23, 56])
        XCTAssertTrue(out.holders.isEmpty)
    }

    func testAnExtractBesideTheMapIsSkippedUnlessNamedByHand() throws {
        let url = try extract("far.osm.pbf", header: [30, 60, 31, 61])
        XCTAssertTrue(try measured([(url, nil)]).grounds.isEmpty)
        XCTAssertThrowsError(try measured([(url, nil)], named: true)) { error in
            guard case RecoveryTrouble.extractMissesMap(let missed, _) = error else {
                return XCTFail("\(error)")
            }
            XCTAssertEqual(missed, url)
        }
    }

    func testEachExtractGetsItsOwnGroundRatherThan1BoxOverTheGap() throws {
        let west = try extract("west.osm.pbf", header: [20, 54, 20.5, 54.5])
        let east = try extract("east.osm.pbf", header: [22.5, 55.5, 23, 56])
        let out = try measured([(west, nil), (east, nil)])
        XCTAssertEqual(out.grounds.count, 2)
        assertGround(out.grounds[0], [20, 54, 20.5, 54.5])
        assertGround(out.grounds[1], [22.5, 55.5, 23, 56])
    }

    private func extract(
        _ name: String,
        header: [Double]? = nil,
        nodes: [(lat: Double, lon: Double)] = []
    ) throws -> URL {
        let url = directory.appendingPathComponent(name)
        let writer = try PBFWriter(to: url)
        writer.header(bbox: header.map { BBox(minLon: $0[0], minLat: $0[1], maxLon: $0[2], maxLat: $0[3]) })
        writer.nodes(nodes.enumerated().map { PBFNode(id: Int64($0 + 1), lat: $1.lat, lon: $1.lon, tags: []) })
        try writer.finish()
        return url
    }

    private func measured(
        _ extracts: [(file: URL, outline: Region?)],
        named: Bool = false,
        log: Log = Log()
    ) throws -> (grounds: [ImgGround], holders: [Region], wholeFrame: Bool) {
        try ExtractGrounds(extracts: extracts, frame: frame, named: named, log: log).measured()
    }

    private func assertGround(
        _ ground: ImgGround,
        _ expected: [Double],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let want = ImgGround(box(expected))
        XCTAssertEqual(
            [ground.minLon, ground.minLat, ground.maxLon, ground.maxLat],
            [want.minLon, want.minLat, want.maxLon, want.maxLat],
            file: file,
            line: line
        )
    }

    func testAnExtractWithTheSidesOfItsBoxSwappedIsMeasuredFromTheNodes() throws {
        let url = try extract("swapped.osm.pbf", header: [23, 54, 20, 56], nodes: [(54.5, 21), (55, 22)])
        assertGround(try XCTUnwrap(try measured([(url, nil)], named: true).grounds.first), [21, 54.5, 22, 55])
    }

    func testABoxOver180HasTheGroundOfBothSides() throws {
        let url = try extract("past.osm.pbf", header: [178, -18, 182, -16])
        let frame = BBox(minLon: 177, minLat: -19, maxLon: 183, maxLat: -15)
        let found = try ExtractGrounds(extracts: [(url, nil)], frame: frame, named: true, log: Log()).measured()
        XCTAssertEqual(found.grounds.count, 2)
        assertGround(found.grounds[0], [178, -18, 180, -16])
        assertGround(found.grounds[1], [-180, -18, -178, -16])
    }
}

import XCTest

@testable import kmap

final class OSMCensusTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-census-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func census(
        nodes: Int,
        ways: [(id: Int64, refs: [Int64], tags: [(String, String)])]
    )
        throws -> OSMCensus
    {
        let url = directory.appendingPathComponent("in.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        if nodes > 0 {
            writer.nodes(
                (1...nodes).map {
                    PBFNode(id: Int64($0), lat: 44.5, lon: 33.5, tags: [])
                }
            )
        }
        if !ways.isEmpty {
            writer.ways(ways.map { PBFWay(id: $0.id, refs: $0.refs, tags: $0.tags) })
        }
        try writer.finish()
        var counted = OSMCensus()
        try PBFReader(url: url).read(into: &counted)
        return counted
    }

    func testEveryNodeAndWayIsCounted() throws {
        let counted = try census(
            nodes: 5,
            ways: [
                (10, [1, 2, 3], [("highway", "track")]),
                (11, [3, 4], [("barrier", "fence")]),
                (12, [4, 5], [("landuse", "meadow")])
            ]
        )
        XCTAssertEqual(counted.nodes, 5)
        XCTAssertEqual(counted.ways, 3)
    }

    func testObjectsCarryingHouseNumbersAreCounted() throws {
        // The address search of mkgmap is made from them.
        let counted = try census(
            nodes: 2,
            ways: [
                (10, [1, 2], [("building", "yes"), ("addr:housenumber", "17")]),
                (11, [1, 2], [("highway", "residential")])
            ]
        )
        XCTAssertEqual(counted.addresses, 1)
    }

    func testRoadsAreCountedWithTheirPointsAndNothingElseIs() throws {
        let counted = try census(
            nodes: 6,
            ways: [
                (10, [1, 2, 3], [("highway", "residential")]),
                (11, [3, 4, 5, 6], [("highway", "path")]),
                (12, [1, 6], [("highway", "proposed")])  // not a way anything routes on
            ]
        )
        XCTAssertEqual(counted.roads, 2)
        XCTAssertEqual(counted.roadPoints, 3 + 4)
        XCTAssertEqual(counted.obstacles, 0)
    }

    func testAWayIsCountedAsARoadOrAnObstacleAndNeverAsBoth() throws {
        let counted = try census(
            nodes: 3,
            ways: [
                (10, [1, 2, 3], [("highway", "track"), ("barrier", "fence")])
            ]
        )
        XCTAssertEqual(counted.roads, 1)
        XCTAssertEqual(counted.roadPoints, 3)
        XCTAssertEqual(counted.obstacles, 0)
        XCTAssertEqual(counted.obstaclePoints, 0)
    }

    func testObstaclesAreCountedWithTheirPoints() throws {
        let counted = try census(
            nodes: 8,
            ways: [
                (10, [1, 2], [("barrier", "fence")]),
                (11, [3, 4, 5], [("building", "yes")]),
                (12, [6, 7, 8], [("natural", "cliff")]),
                (13, [1, 8], [("landuse", "meadow")])  // neither road nor obstacle
            ]
        )
        XCTAssertEqual(counted.obstacles, 3)
        XCTAssertEqual(counted.obstaclePoints, 2 + 3 + 3)
        XCTAssertEqual(counted.roads, 0)
    }

    func testAnEmptyExtractCountsNothingRatherThanFailing() throws {
        let counted = try census(nodes: 0, ways: [])
        XCTAssertEqual(counted.nodes, 0)
        XCTAssertEqual(counted.ways, 0)
        XCTAssertEqual(counted.roads, 0)
    }

    /// `barrier=no` and `building=no` are no obstacles.
    func testTheCensusCountsWhatTheRepairReads() throws {
        let ways: [(id: Int64, refs: [Int64], tags: [(String, String)])] = [
            (10, [1, 2], [("barrier", "no")]), (11, [1, 2], [("building", "no")]), (12, [1, 2], [("barrier", "kerb")]),
            (13, [1, 2], [("highway", "steps")]), (14, [1], [("highway", "path")]), (15, [2], [("barrier", "fence")])
        ]
        let counted = try census(nodes: 2, ways: ways)
        let read = try RoadNetworkLoader(url: directory.appendingPathComponent("in.osm.pbf")).load()
        XCTAssertEqual([counted.roads, counted.obstacles], [read.roadCount, read.obstacleCount])
        XCTAssertEqual(counted.obstacles, 1)
    }
}

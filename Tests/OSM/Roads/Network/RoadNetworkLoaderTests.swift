import XCTest

@testable import kmap

final class RoadNetworkLoaderTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-network-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func path(_ name: String) -> URL { directory.appendingPathComponent(name) }

    /// The nodes are along a line.
    private func extract(
        _ name: String,
        ways: [(
            id: Int64, refs: [Int64],
            tags: [(String, String)]
        )],
        nodes: [Int64]
    ) throws -> URL {
        let url = path(name)
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            nodes.map {
                PBFNode(id: $0, lat: 44.5 + Double($0) * 1e-4, lon: 33.5, tags: [])
            }
        )
        writer.ways(ways.map { PBFWay(id: $0.id, refs: $0.refs, tags: $0.tags) })
        try writer.finish()
        return url
    }

    /// A road without points on the map goes, and the others keep their own.
    func testARoadIsPlainByItsTags() throws {
        let url = try extract(
            "plain.osm.pbf",
            ways: [
                (1, [10, 11], [("highway", "track")]), (2, [90, 91], [("highway", "track")]),
                (3, [11, 12], [("highway", "primary")]), (4, [10, 12], [("highway", "path")]),
                (5, [10, 13], [("man_made", "pier")])
            ],
            nodes: [10, 11, 12, 13]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayID, [1, 3, 4, 5])
        XCTAssertEqual(network.isPlain, [true, false, true, false])
    }

    func testARoadComesBackWithItsPointsInOrder() throws {
        let url = try extract(
            "road.osm.pbf",
            ways: [(1, [10, 11, 12], [("highway", "track")])],
            nodes: [10, 11, 12]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayCount, 1)
        XCTAssertEqual(network.wayID, [1])
        XCTAssertEqual(Array(network.points(of: 0)), [0, 1, 2])
        XCTAssertEqual(network.refs, [10, 11, 12])
        XCTAssertLessThan(network.lat[0], network.lat[1])
    }

    /// The repair does not join it.
    func testANodeTaggedNoExitIsRead() throws {
        let url = path("noexit.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 10, lat: 44.5, lon: 33.5, tags: [("noexit", "yes")]),
            PBFNode(id: 11, lat: 44.6, lon: 33.5, tags: [("noexit", "no")]),
            PBFNode(id: 12, lat: 44.7, lon: 33.5, tags: [("highway", "crossing")])
        ])
        writer.ways([PBFWay(id: 1, refs: [10, 11, 12], tags: [("highway", "track")])])
        try writer.finish()
        XCTAssertEqual(try RoadNetworkLoader(url: url).load().noExit, [10])
    }

    /// The repair does not join it.
    func testANodeTaggedAsAGateIsRead() throws {
        let url = path("gates.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 10, lat: 44.5, lon: 33.5, tags: [("barrier", "gate")]),
            PBFNode(id: 11, lat: 44.6, lon: 33.5, tags: [("barrier", "bollard")]),
            PBFNode(id: 12, lat: 44.7, lon: 33.5, tags: [("barrier", "lift_gate")])
        ])
        writer.ways([PBFWay(id: 1, refs: [10, 11, 12], tags: [("highway", "track")])])
        try writer.finish()
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.gates, [10, 12])
        XCTAssertEqual(network.barriers, [10, 11, 12])
    }

    /// A byte has numbers for 255 words.
    func testAnObstacleWordPastTheLastNumberIsNoWordRatherThanAnother() throws {
        let words = (0..<300).map { "kind\($0)" }
        let url = try extract(
            "words.osm.pbf",
            ways: words.enumerated().map { (Int64($0.offset + 1), [10, 11], [("barrier", $0.element)]) },
            nodes: [10, 11]
        )
        let network = try RoadNetworkLoader(url: url).load()
        let named = (0..<network.obstacleCount).map { network.vocabulary[Int(network.obstacleWord[$0])] }
        XCTAssertEqual(named.filter { $0 == "kind0" }.count, 1)
        XCTAssertEqual(named.last, "")
    }

    func testAWayNamingNodesTheExtractDoesNotHoldKeepsTheRest() throws {
        // The cut of an extract runs through ways.
        let url = try extract(
            "cut.osm.pbf",
            ways: [(1, [10, 999, 11, 12], [("highway", "path")])],
            nodes: [10, 11, 12]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayCount, 1)
        XCTAssertEqual(network.refs, [10, 11, 12])
    }

    func testAWayLeftWithOneNodeIsDroppedEntirely() throws {
        let url = try extract(
            "stub.osm.pbf",
            ways: [
                (1, [10, 998, 999], [("highway", "path")]),
                (2, [10, 11], [("highway", "path")])
            ],
            nodes: [10, 11]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayID, [2])
        XCTAssertEqual(network.refs, [10, 11])
    }

    func testAWayThatIsNeitherRoadNorObstacleIsIgnored() throws {
        let url = try extract(
            "landuse.osm.pbf",
            ways: [(1, [10, 11], [("landuse", "meadow")])],
            nodes: [10, 11]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayCount, 0)
        XCTAssertEqual(network.obstacleCount, 0)
    }

    func testObstaclesComeBackWithTheirKindWordAndHeight() throws {
        let url = try extract(
            "obstacles.osm.pbf",
            ways: [
                (1, [10, 11], [("barrier", "fence"), ("height", "1.8")]),
                (2, [11, 12], [("natural", "cliff")])
            ],
            nodes: [10, 11, 12]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.obstacleCount, 2)
        XCTAssertEqual(network.obstacleKind[0], ObstacleKind.fence.rawValue)
        XCTAssertEqual(network.obstacleKind[1], ObstacleKind.cliff.rawValue)
        XCTAssertEqual(network.vocabulary[Int(network.obstacleWord[0])], "fence")
        XCTAssertEqual(network.vocabulary[Int(network.obstacleWord[1])], "cliff")
        XCTAssertEqual(network.obstacleHeight[0], 1.8, accuracy: 0.001)
        XCTAssertTrue(network.obstacleHeight[1].isNaN)
    }

    func testHeightsAreReadHoweverOSMSpellsThem() throws {
        let spellings = [("2", Float(2)), ("2.5", 2.5), ("2,5", 2.5), ("3 m", 3)]
        for (index, spelling) in spellings.enumerated() {
            let url = try extract(
                "height\(index).osm.pbf",
                ways: [
                    (
                        1, [10, 11],
                        [("barrier", "wall"), ("height", spelling.0)]
                    )
                ],
                nodes: [10, 11]
            )
            let network = try RoadNetworkLoader(url: url).load()
            XCTAssertEqual(network.obstacleHeight[0], spelling.1, accuracy: 0.001, spelling.0)
        }
    }

    func testAHeightThatIsNotANumberIsNoHeight() throws {
        let url = try extract(
            "badheight.osm.pbf",
            ways: [(1, [10, 11], [("barrier", "wall"), ("height", "tall")])],
            nodes: [10, 11]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertTrue(network.obstacleHeight[0].isNaN)
    }

    func testTheVocabularyIsInternedNotRepeated() throws {
        let url = try extract(
            "words.osm.pbf",
            ways: [
                (1, [10, 11], [("barrier", "fence")]),
                (2, [11, 12], [("barrier", "fence")]),
                (3, [10, 12], [("barrier", "wall")])
            ],
            nodes: [10, 11, 12]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.obstacleCount, 3)
        XCTAssertEqual(network.obstacleWord[0], network.obstacleWord[1])
        XCTAssertNotEqual(network.obstacleWord[0], network.obstacleWord[2])
        XCTAssertEqual(Set(network.vocabulary), ["fence", "wall"])
    }

    func testWhichObstacleAPointBelongsTo() throws {
        let url = try extract(
            "owning.osm.pbf",
            ways: [
                (1, [10, 11, 12], [("barrier", "fence")]),
                (2, [12, 13], [("barrier", "wall")])
            ],
            nodes: [10, 11, 12, 13]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.obstacleOwning(point: 0), 0)
        XCTAssertEqual(network.obstacleOwning(point: 2), 0)
        XCTAssertEqual(network.obstacleOwning(point: 3), 1)
        XCTAssertEqual(network.obstacleOwning(point: 4), 1)
    }

    func testAWayOfOnePointIsNotAWay() throws {
        let url = try extract(
            "point.osm.pbf",
            ways: [(1, [10], [("highway", "path")])],
            nodes: [10]
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayCount, 0)
    }

    func testManyWaysAndNodesAllArriveWithTheRightPlaces() throws {
        // More than a batch, with interleaved ids.
        var ways: [(id: Int64, refs: [Int64], tags: [(String, String)])] = []
        var nodes: [Int64] = []
        for i in Int64(0)..<5_000 {
            nodes.append(i * 2 + 1)
            ways.append((i + 1, [i * 2 + 1, (i * 2 + 3)], [("highway", "track")]))
        }
        nodes.append(10_001)
        let url = try extract("many.osm.pbf", ways: ways, nodes: nodes)
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayCount, 5_000)
        for way in 0..<network.wayCount {
            let range = network.points(of: way)
            XCTAssertEqual(range.count, 2, "way \(way)")
            XCTAssertEqual(network.refs[range.lowerBound], Int64(way) * 2 + 1)
            XCTAssertGreaterThan(network.lat[range.lowerBound], 44.5)
        }
    }

    func testAWayThroughABuildingIsAPassage() throws {
        let url = try extract(
            "passage.osm.pbf",
            ways: [
                (1, [10, 11], [("highway", "footway"), ("tunnel", "building_passage")]),
                (2, [11, 12], [("highway", "footway"), ("tunnel", "yes")])
            ],
            nodes: [10, 11, 12]
        )
        XCTAssertEqual(try RoadNetworkLoader(url: url).load().passages, [1])
    }

    func testAWayWithBarrierNoIsNoObstacle() throws {
        let url = try extract(
            "no-barrier.osm.pbf",
            ways: [(1, [10, 11], [("barrier", "no")]), (2, [10, 11], [("barrier", "wall")])],
            nodes: [10, 11]
        )
        XCTAssertEqual(try RoadNetworkLoader(url: url).load().obstacleCount, 1)
    }

    /// The points of the second block are numbered after those of the first.
    func testTheRoadsOf2BlocksKeepTheirPoints() throws {
        let count = Int64(9000)
        let url = try extract(
            "blocks.osm.pbf",
            ways: (0..<count).map { ($0 + 1, [$0 + 1, $0 + 2], [("highway", "path")]) },
            nodes: Array(1...count + 1)
        )
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.wayCount, Int(count))
        for way in 0..<Int(count) {
            let refs = Array(network.refs[network.points(of: way)])
            XCTAssertEqual(refs, [Int64(way) + 1, Int64(way) + 2])
            if refs != [Int64(way) + 1, Int64(way) + 2] { break }
        }
    }

    func testAMeasuredHeightGoesBeforeAnEstimate() throws {
        for (index, tags) in [[("height", "2"), ("est_height", "5")], [("est_height", "5"), ("height", "2")]]
            .enumerated()
        {
            let url = try extract(
                "both\(index).osm.pbf",
                ways: [(1, [10, 11], [("barrier", "wall")] + tags)],
                nodes: [10, 11]
            )
            XCTAssertEqual(try RoadNetworkLoader(url: url).load().obstacleHeight, [2])
        }
    }

    func testARoadAcrossTheMeridianGoesOnPastIt() throws {
        let url = path("seam.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: -16, lon: 179.9, tags: []), PBFNode(id: 2, lat: -16, lon: -179.9, tags: []),
            PBFNode(id: 3, lat: -16, lon: -179.8, tags: []), PBFNode(id: 4, lat: -16, lon: 179.8, tags: [])
        ])
        writer.ways([
            PBFWay(id: 1, refs: [1, 2, 3], tags: [("highway", "path")]),
            PBFWay(id: 2, refs: [3, 1, 4], tags: [("highway", "path")]),
            PBFWay(id: 3, refs: [1, 2], tags: [("man_made", "pier")])
        ])
        try writer.finish()
        let network = try RoadNetworkLoader(url: url).load(), lon = network.lon
        XCTAssertEqual(lon.count, 8)
        for (found, wanted) in zip(lon, [179.9, 180.1, 180.2, 180.2, 179.9, 179.8, 179.9, 180.1]) {
            XCTAssertEqual(found, wanted, accuracy: 1e-6)
        }
    }

    /// The degree past 180 has no node, so the longitudes of the extract begin at -180.
    func testASegmentAcrossAnEmptyDegreeIsShortToo() throws {
        let url = path("wide.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: -16, lon: 179.9, tags: []), PBFNode(id: 2, lat: -16, lon: -178.5, tags: []),
            PBFNode(id: 3, lat: -16, lon: -178.4, tags: [])
        ])
        writer.ways([
            PBFWay(id: 1, refs: [1, 2, 3], tags: [("highway", "path")]),
            PBFWay(id: 2, refs: [3, 2, 1], tags: [("highway", "path")])
        ])
        try writer.finish()
        let lon = try RoadNetworkLoader(url: url).load().lon
        for (found, wanted) in zip(lon, [179.9, 181.5, 181.6, -178.4, -178.5, -180.1]) {
            XCTAssertEqual(found, wanted, accuracy: 1e-6)
        }
    }

    /// A road past the cut of the extract has no places, and a pier 1.
    func testAWayWithoutPlacesIsNotCounted() throws {
        let ways: [(id: Int64, refs: [Int64], tags: [(String, String)])] = [
            (1, [90, 91], [("highway", "path")]), (2, [10, 11], [("highway", "path")]),
            (3, [10, 90], [("man_made", "pier")]), (4, [10, 11], [("man_made", "pier")])
        ]
        let network = try RoadNetworkLoader(url: extract("cut.osm.pbf", ways: ways, nodes: [10, 11])).load()
        XCTAssertEqual(network.wayID, [2, 4])
        XCTAssertEqual(network.roadCount, 1)
    }

    /// The merges take their nodes too.
    func testTheRoutesThatAreNoRoadsAreRead() throws {
        let tags = [("highway", "ladder"), ("railway", "platform"), ("route", "ferry"), ("man_made", "pier")]
        let others = [("highway", "track"), ("railway", "rail"), ("man_made", "cutline")]
        let ways = (tags + others).enumerated().map { (id: Int64($0 + 1), refs: [Int64($0 + 10), 20], tags: [$1]) }
        let network = try RoadNetworkLoader(url: extract("routes.osm.pbf", ways: ways, nodes: Array(10...20))).load()
        XCTAssertEqual(network.followerRefs, [10, 20, 11, 20, 12, 20, 13, 20])
        XCTAssertEqual(network.followerStart, [0, 2, 4, 6, 8])
        XCTAssertEqual(network.wayID, [5, 2, 3, 4], "a ladder has no route")
        XCTAssertEqual(network.roadCount, 1)
        XCTAssertEqual(network.roadRefs, [14, 20])
        XCTAssertEqual(network.routeRefs, [11, 20, 12, 20, 13, 20])
        let found = network.followers(among: [11, 12, 20])
        XCTAssertEqual(found, [11: [[11, 20]], 12: [[12, 20]], 20: [[11, 20], [12, 20]]])
    }

    /// The tags of the relation count, and the inner ring of a platform is no route.
    func testABuildingOfARelationIsAnObstacleAndAPlatformARoute() throws {
        let url = path("outlines.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes((10...16).map { PBFNode(id: $0, lat: 44.5 + Double($0) * 1e-4, lon: 33.5, tags: []) })
        writer.ways([
            PBFWay(id: 1, refs: [10, 11], tags: [("highway", "path")]),
            PBFWay(id: 2, refs: [11, 12, 13], tags: []), PBFWay(id: 3, refs: [13, 11], tags: [])
        ])
        // In a block of their own.
        writer.ways([
            PBFWay(id: 4, refs: [14, 15, 16, 14], tags: []), PBFWay(id: 5, refs: [15, 16], tags: [])
        ])
        func relation(
            _ id: Int64,
            _ ways: [Int64],
            inner: [Int64] = [],
            _ tags: [(String, String)]
        ) -> PBFRelation {
            let members = ways.map { PBFMember(kind: 1, ref: $0, role: "outer") }
            return PBFRelation(
                id: id,
                members: members + inner.map { PBFMember(kind: 1, ref: $0, role: "inner") },
                tags: tags
            )
        }
        writer.relations([
            // A road stays one.
            relation(
                1,
                [2, 1, 99],
                inner: [3],
                [("type", "multipolygon"), ("building", "yes"), ("height", "7"), ("layer", "2")]
            ),
            relation(2, [4], inner: [5], [("type", "multipolygon"), ("railway", "platform"), ("layer", "1")]),
            relation(3, [5], [("type", "site"), ("building", "yes")])
        ])
        try writer.finish()
        let network = try RoadNetworkLoader(url: url).load()
        XCTAssertEqual(network.obstacleKind, [ObstacleKind.building.rawValue, ObstacleKind.building.rawValue])
        XCTAssertEqual(network.obstacleStart, [0, 3, 5])
        XCTAssertEqual(network.obstacleHeight, [7, 7])
        XCTAssertEqual(network.obstacleLevel, [8, 8])
        XCTAssertEqual(network.obstacleWord.map { network.vocabulary[Int($0)] }, ["building", "building"])
        XCTAssertEqual(network.wayID, [1, 4])
        XCTAssertEqual(network.level, [0, 4])
        XCTAssertEqual(network.roadCount, 1)
        XCTAssertEqual(network.followerRefs, [14, 15, 16, 14])
        XCTAssertEqual(network.routeOutlines, [4])
        XCTAssertEqual(network.lat[2], 44.5014, accuracy: 1e-6)
    }
}

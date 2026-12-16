import XCTest

@testable import kmap

final class NodeBlockTests: NodeRunTestCase {
    func testANodeComesBackWhereItWasPut() throws {
        let out = try roundTrip {
            $0.nodes([PBFNode(id: 1, lat: 44.6166, lon: 33.5254, tags: [])])
        }
        XCTAssertEqual(out.nodes.count, 1)
        XCTAssertEqual(out.nodes[0].id, 1)
        // 1e-7 deg is about 1 cm.
        XCTAssertEqual(out.nodes[0].lat, 44.6166, accuracy: 1e-7)
        XCTAssertEqual(out.nodes[0].lon, 33.5254, accuracy: 1e-7)
    }

    func testCoordinatesSurviveEveryCornerOfTheWorld() throws {
        let places: [(Double, Double)] = [
            (0, 0), (90, 180), (-90, -180), (89.9999999, 179.9999999),
            (-33.8688, 151.2093), (78.2232, 15.6469), (-54.8019, -68.3030)
        ]
        let out = try roundTrip { writer in
            writer.nodes(
                places.enumerated().map { i, place in
                    PBFNode(id: Int64(i + 1), lat: place.0, lon: place.1, tags: [])
                }
            )
        }
        XCTAssertEqual(out.nodes.count, places.count)
        for (i, place) in places.enumerated() {
            XCTAssertEqual(out.nodes[i].lat, place.0, accuracy: 1e-7, "lat \(place)")
            XCTAssertEqual(out.nodes[i].lon, place.1, accuracy: 1e-7, "lon \(place)")
        }
    }

    func testNodeTagsSurviveIncludingRepeatsAndAlphabets() throws {
        let out = try roundTrip { writer in
            writer.nodes([
                PBFNode(
                    id: 1,
                    lat: 0,
                    lon: 0,
                    tags: [("barrier", "gate"), ("name", "Ливадия")]
                ),
                PBFNode(
                    id: 2,
                    lat: 0,
                    lon: 0,
                    tags: [("barrier", "gate")]
                ),  // same strings again
                PBFNode(id: 3, lat: 0, lon: 0, tags: [])
            ])
        }
        XCTAssertEqual(out.nodes[0].tags.map(\.0), ["barrier", "name"])
        XCTAssertEqual(out.nodes[0].tags.map(\.1), ["gate", "Ливадия"])
        XCTAssertEqual(out.nodes[1].tags.map(\.1), ["gate"])
        XCTAssertTrue(out.nodes[2].tags.isEmpty)
    }

    func testNegativeAndVeryLargeIDsSurvive() throws {
        // Contours have a high base, and some ids are negative.
        let ids: [Int64] = [-5_000_000_000, -1, 1, 8_000_000_000_000, Int64.max / 4]
        let out = try roundTrip { writer in
            writer.nodes(ids.map { PBFNode(id: $0, lat: 0, lon: 0, tags: []) })
        }
        XCTAssertEqual(out.nodes.map(\.id), ids.sorted())
    }

    /// The sums of a damaged extract wrap, and their difference is not to trap.
    func testIDsAtBothEndsOfTheRangeAreWrittenWithoutATrap() throws {
        let out = try roundTrip { writer in
            writer.nodes([Int64.min + 1, Int64.max].map { PBFNode(id: $0, lat: 0, lon: 0, tags: []) })
            writer.ways([PBFWay(id: 1, refs: [Int64.max, Int64.min, 0], tags: [])])
        }
        XCTAssertEqual(out.nodes.map(\.id), [Int64.min + 1, Int64.max])
        XCTAssertEqual(out.ways.first?.refs, [Int64.max, Int64.min, 0])
    }

    func testNodeRunsWriteTheBytesTheNodesThemselvesWrite() throws {
        let nodes = sampleNodes(0..<500)
        let plain = try bytes("plain.pbf") { $0.nodes(nodes) }
        // 1 run; 3 runs, the middle one in 2 stretches; every word twice.
        let whole = run(of: nodes)
        XCTAssertEqual(try bytes("a.pbf") { $0.nodes(runs: [(whole, 0..<500)]) }, plain)
        let first = run(of: Array(nodes[0..<120])), second = run(of: Array(nodes[120..<350]))
        let third = run(of: Array(nodes[350...]))
        XCTAssertEqual(
            try bytes("b.pbf") {
                $0.nodes(runs: [(first, 0..<120), (second, 0..<100), (second, 100..<230), (third, 0..<150)])
            },
            plain
        )
        let doubled = run(of: nodes, doubling: true)
        XCTAssertEqual(try bytes("c.pbf") { $0.nodes(runs: [(doubled, 0..<500)]) }, plain)
        XCTAssertEqual(
            try bytes("d.pbf") { $0.nodes(runs: [(whole, 100..<200)]) },
            try bytes("e.pbf") { $0.nodes(Array(nodes[100..<200])) }
        )
    }

    func testRunsAreCutWhereTheNodesThemselvesAre() throws {
        let nodes = sampleNodes(0..<(PrimitiveBlock.mostElements + 900))
        let first = run(of: Array(nodes[..<700])), second = run(of: Array(nodes[700...]))
        let byRuns = try bytes("a.pbf") { $0.nodes(runs: [(first, 0..<first.count), (second, 0..<second.count)]) }
        XCTAssertEqual(byRuns, try bytes("b.pbf") { $0.nodes(nodes) })
        XCTAssertEqual(
            BlockCutter.blobs(NodeBlock.self, of: [(first, 0..<first.count), (second, 0..<second.count)]).count,
            2
        )
    }

    func testABlockIsCutBySizeToo() {
        let name = String(repeating: "x", count: 255)
        var nodes: [PBFNode] = []
        for id in Int64(1)...12_000 {
            let tags: [(String, String)] = (0..<6).map { ("k\($0)", "\(id) \($0) " + name) }
            nodes.append(PBFNode(id: id, lat: 1, lon: 1, tags: tags))
        }
        let run = run(of: nodes)
        let blobs = BlockCutter.blobs(NodeBlock.self, of: [(run, 0..<run.count)])
        XCTAssertEqual(blobs.count, 2)
        for case .toCompress(_, let payload) in blobs {
            XCTAssertLessThan(payload.count, PBFSchema.usualUncompressedBlob + 10_000)
        }
    }

    func testAPlaceIsRoundedToTheNearestStep() throws {
        let places = [44.500004, -44.500004]
        let nodes = places.enumerated().map { PBFNode(id: Int64($0 + 1), lat: $1 / 2, lon: $1, tags: []) }
        let found = try roundTrip { $0.nodes(nodes) }.nodes
        XCTAssertEqual(found.map { Int64(($0.lon * 1e7).rounded()) }, [445000040, -445000040])
        XCTAssertEqual(found.map { Int64(($0.lat * 1e7).rounded()) }, [222500020, -222500020])
    }
}

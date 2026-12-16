import XCTest

@testable import kmap

/// An OSM node has no reference to its ways, so a style rule cannot tell the kind of a gate.
final class BarrierScanTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-barriers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func classify(
        nodes: [(id: Int64, tags: [(String, String)])],
        ways: [(id: Int64, refs: [Int64], tags: [(String, String)])]
    )
        throws -> [Int64: String]
    {
        let url = directory.appendingPathComponent("in.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            nodes.map {
                PBFNode(id: $0.id, lat: 44.5, lon: 33.5, tags: $0.tags)
            }
        )
        if !ways.isEmpty {
            writer.ways(ways.map { PBFWay(id: $0.id, refs: $0.refs, tags: $0.tags) })
        }
        try writer.finish()
        return try BarrierScan.scan(url).barriers
    }

    private let gate: [(String, String)] = [("barrier", "gate")]

    /// Not the joint between its 2 pieces.
    func testTheEndsOfAViaFerrataRouteAreFound() throws {
        let url = directory.appendingPathComponent("ferrata.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes((1...6).map { PBFNode(id: $0, lat: 44.5, lon: 33.5, tags: []) })
        let ferrata = [("highway", "via_ferrata")]
        writer.ways([
            PBFWay(id: 1, refs: [1, 2, 3], tags: ferrata),
            PBFWay(id: 2, refs: [3, 4], tags: ferrata),
            PBFWay(id: 3, refs: [5, 6], tags: [("highway", "path")]),
            // A branch, whose start is no end of the route.
            PBFWay(id: 4, refs: [2, 5], tags: ferrata)
        ])
        try writer.finish()
        XCTAssertEqual(try BarrierScan.scan(url).ferrataEnds, [1, 4, 5])
    }

    func testAGateOnAPathIsAPathGate() throws {
        let result = try classify(
            nodes: [(1, gate), (2, [])],
            ways: [(10, [1, 2], [("highway", "track")])]
        )
        XCTAssertEqual(result[1], "path")
        XCTAssertNil(result[2])
    }

    func testEachClassOfWayIsToldApart() throws {
        for (highway, expected) in [
            ("footway", "path"), ("steps", "path"),
            ("service", "minor"), ("residential", "minor"),
            // Closed to cars, as a drive.
            ("pedestrian", "minor"),
            ("primary", "major"), ("motorway", "major"),
            ("tertiary", "major")
        ] {
            let result = try classify(
                nodes: [(1, gate), (2, [])],
                ways: [(10, [1, 2], [("highway", highway)])]
            )
            XCTAssertEqual(result[1], expected, highway)
        }
    }

    func testAGateSetIntoAFenceIsAFrontGate() throws {
        for barrier in ["fence", "wall", "hedge", "retaining_wall", "city_wall", "guard_rail"] {
            let result = try classify(
                nodes: [(1, gate), (2, [])],
                ways: [(10, [1, 2], [("barrier", barrier)])]
            )
            XCTAssertEqual(result[1], "fence", barrier)
        }
    }

    func testAGateOnNothingAtAllIsStillReported() throws {
        // Without `none` no rule of the style would apply.
        let result = try classify(nodes: [(1, gate)], ways: [])
        XCTAssertEqual(result[1], "none")
    }

    func testARoadWinsOverTheFenceTheGateIsAlsoPartOf() throws {
        let result = try classify(
            nodes: [(1, gate), (2, []), (3, [])],
            ways: [
                (10, [1, 2], [("barrier", "fence")]),
                (11, [1, 3], [("highway", "service")])
            ]
        )
        XCTAssertEqual(result[1], "minor")
    }

    func testTheWayThatMattersMostWinsHoweverTheyAreOrdered() throws {
        // The order is path, minor, major, fence.
        let result = try classify(
            nodes: [(1, gate), (2, []), (3, [])],
            ways: [
                (10, [1, 2], [("highway", "primary")]),
                (11, [1, 3], [("highway", "path")])
            ]
        )
        XCTAssertEqual(result[1], "path")

        let other = try classify(
            nodes: [(1, gate), (2, []), (3, [])],
            ways: [
                (10, [1, 2], [("highway", "path")]),
                (11, [1, 3], [("highway", "primary")])
            ]
        )
        XCTAssertEqual(other[1], "path")
    }

    func testEveryKindOfBarrierNodeIsCounted() throws {
        for kind in [
            "gate", "lift_gate", "swing_gate", "kissing_gate", "bollard",
            "block", "cycle_barrier", "stile", "bus_trap", "chain", "gate_lock"
        ] {
            let result = try classify(nodes: [(1, [("barrier", kind)])], ways: [])
            XCTAssertEqual(result[1], "none", kind)
        }
    }

    func testSomethingThatIsNotABarrierIsNotCounted() throws {
        let result = try classify(
            nodes: [
                (1, [("barrier", "turnstile")]),
                (2, [("highway", "crossing")]),
                (3, [])
            ],
            ways: []
        )
        XCTAssertTrue(result.isEmpty)
    }

    func testANodeOfAWayThatIsNeitherRoadNorFenceIsLeftAlone() throws {
        let result = try classify(
            nodes: [(1, gate), (2, [])],
            ways: [(10, [1, 2], [("landuse", "meadow")])]
        )
        XCTAssertEqual(result[1], "none")
    }

    func testManyNodesAndWaysAcrossManyBlocks() throws {
        // More blocks than in a batch.
        var nodes: [(id: Int64, tags: [(String, String)])] = []
        var ways: [(id: Int64, refs: [Int64], tags: [(String, String)])] = []
        for i in Int64(1)...20_000 {
            nodes.append((i, i % 100 == 0 ? gate : []))
        }
        for i in Int64(0)..<2_000 {
            ways.append(
                (
                    30_000 + i, [i * 10 + 1, i * 10 + 2],
                    [("highway", i % 2 == 0 ? "track" : "primary")]
                )
            )
        }
        let result = try classify(nodes: nodes, ways: ways)
        XCTAssertEqual(result.count, 200)
        XCTAssertTrue(
            result.values.allSatisfy {
                ["none", "path", "minor", "major", "fence"].contains($0)
            }
        )
    }

    func testTheFilterNeverHidesARealBarrier() throws {
        // The filter may have false positives, never false negatives.
        var nodes: [(id: Int64, tags: [(String, String)])] = []
        var refs: [Int64] = []
        for i in Int64(1)...5_000 {
            nodes.append((i * 7, gate))
            refs.append(i * 7)
        }
        let result = try classify(
            nodes: nodes,
            ways: [(1, refs, [("highway", "track")])]
        )
        XCTAssertEqual(result.count, 5_000)
        XCTAssertTrue(result.values.allSatisfy { $0 == "path" })
    }
}

import XCTest

@testable import kmap

final class WaterScanTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")
    /// Of the lake, then of the island.
    private let corners: [(Int64, Double, Double)] = [
        (1, 44.1, 34.1), (2, 44.1, 34.9), (3, 44.9, 34.9), (4, 44.9, 34.1),
        (5, 44.3, 34.3), (6, 44.3, 34.7), (7, 44.7, 34.7), (8, 44.7, 34.3)
    ]

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-water-scan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Filled again by its own tag, as is often mapped, the shore would flood the island.
    func testAShoreThatIsAlsoTaggedAsWaterKeepsItsIsland() throws {
        // The second way goes round the same water the other way.
        for shores: [Int64] in [[10], [10, 12]] {
            let url = directory.appendingPathComponent("lake.osm.pbf")
            let writer = try PBFWriter(to: url)
            writer.header()
            writer.nodes(corners.map { PBFNode(id: $0.0, lat: $0.1, lon: $0.2, tags: []) })
            writer.ways([
                PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: [("natural", "water")]),
                PBFWay(id: 11, refs: [5, 6, 7, 8, 5], tags: []),
                PBFWay(id: 12, refs: [1, 4, 3, 2, 1], tags: shores.contains(12) ? [("natural", "water")] : [])
            ])
            writer.relations([
                PBFRelation(
                    id: 100,
                    members: shores.map { .init(kind: 1, ref: $0, role: "outer") }
                        + [.init(kind: 1, ref: 11, role: "inner")],
                    tags: [("type", "multipolygon"), ("natural", "water")]
                )
            ])
            try writer.finish()

            let bodies = try WaterScan(url: url).bodies()
            let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
            XCTAssertTrue(mask.isWater(lat: 44.2, lon: 34.5), "the lake")
            XCTAssertFalse(mask.isWater(lat: 44.5, lon: 34.5), "the island")
        }
    }

    func testAnExtractWithNoWaterFillsItsPart() throws {
        let url = directory.appendingPathComponent("dry.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 44.1, lon: 34.1, tags: [])])
        try writer.finish()

        let reached = Locked(0.0)
        let bodies = try WaterScan(
            url: url,
            progress: ProgressReport { at in reached.withLock { $0 = max($0, at) } }
        )
        .bodies()
        XCTAssertTrue(bodies.isEmpty)
        XCTAssertEqual(reached.withLock { $0 }, 1, accuracy: 1e-12)
    }

    func testAStoppedScanDoesNotFillItsPart() throws {
        let url = directory.appendingPathComponent("stopped.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.nodes([PBFNode(id: 1, lat: 44.1, lon: 34.1, tags: [])])
        try writer.finish()
        let reached = Locked(0.0)
        let progress = ProgressReport { at in reached.withLock { $0 = max($0, at) } }
        XCTAssertThrowsError(try WaterScan(url: url, shouldStop: { true }, progress: progress).bodies())
        XCTAssertLessThan(reached.withLock { $0 }, 1)
    }

    private func lake(
        type: String,
        island: [(String, String)],
        members: [(Int64, String)] = [(10, "outer"), (11, "inner")],
        file: String = "lake"
    ) throws -> WaterMask? {
        let url = directory.appendingPathComponent("\(type)-\(file)-\(island.count).osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.nodes(corners.map { PBFNode(id: $0.0, lat: $0.1, lon: $0.2, tags: []) })
        writer.ways([
            PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: []), PBFWay(id: 11, refs: [5, 6, 7, 8, 5], tags: island)
        ])
        writer.relations([
            PBFRelation(
                id: 100,
                members: members.map { PBFMember(kind: 1, ref: $0.0, role: $0.1) },
                tags: [("type", type), ("natural", "water")]
            )
        ])
        try writer.finish()
        let bodies = try WaterScan(url: url).bodies()
        return WaterMask(cellAt: 44, 34, water: bodies)
    }

    /// The island is wholly in the ground of the second extract, and its way is not in the first.
    func testAnIslandOfAnotherExtractIsDry() throws {
        var bodies = WaterBodies()
        for (name, nodes) in [("a", [5, 6, 7, 8, 5]), ("b", [])] as [(String, [Int64])] {
            bodies.add(contentsOf: try lake(name, island: nodes))
        }
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
        XCTAssertTrue(mask.isWater(lat: 44.2, lon: 34.5))
        XCTAssertFalse(mask.isWater(lat: 44.5, lon: 34.5))
    }

    /// The rest of the shore of the island is not in the extract.
    func testACutIslandIsClosedStraight() throws {
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: try lake("cut", island: [5, 6, 7])))
        XCTAssertTrue(mask.isWater(lat: 44.2, lon: 34.5), "the lake")
        XCTAssertFalse(mask.isWater(lat: 44.4, lon: 34.6), "what is left of the island")
        XCTAssertTrue(mask.isWater(lat: 44.6, lon: 34.4))
    }

    func testAnIslandWithoutItsRoleIsDry() throws {
        for (at, role) in ["", "outer", "island"].enumerated() {
            for order in [[(10, "outer"), (11, role)], [(11, role), (10, "outer")]] as [[(Int64, String)]] {
                let mask = try lake(type: "multipolygon", island: [], members: order, file: "role\(at)")
                XCTAssertEqual(mask?.isWater(lat: 44.2, lon: 34.5), true, role)
                XCTAssertEqual(mask?.isWater(lat: 44.5, lon: 34.5), false, role)
            }
        }
    }

    func testAnIslandWithoutItsRoleThatIsWaterItselfIsFilled() throws {
        let mask = try lake(
            type: "multipolygon",
            island: [("natural", "water")],
            members: [(10, "outer"), (11, "")],
            file: "own"
        )
        XCTAssertEqual(mask?.isWater(lat: 44.5, lon: 34.5), true)
    }

    /// The way 11 is an island of relation 100 by its place, and has an island of its own.
    func testATaggedShoreOfOneLakeAndIslandOfAnotherKeepsItsIsland() throws {
        let url = directory.appendingPathComponent("two.osm.pbf"), writer = try PBFWriter(to: url)
        let inmost: [(Int64, Double, Double)] = [
            (9, 44.4, 34.4), (12, 44.4, 34.6), (13, 44.6, 34.6), (14, 44.6, 34.4)
        ]
        writer.nodes((corners + inmost).map { PBFNode(id: $0.0, lat: $0.1, lon: $0.2, tags: []) })
        writer.ways([
            PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: []),
            PBFWay(id: 11, refs: [5, 6, 7, 8, 5], tags: [("natural", "water")]),
            PBFWay(id: 12, refs: [9, 12, 13, 14, 9], tags: [])
        ])
        func relation(_ id: Int64, _ members: [(Int64, String)]) -> PBFRelation {
            PBFRelation(
                id: id,
                members: members.map { PBFMember(kind: 1, ref: $0.0, role: $0.1) },
                tags: [("type", "multipolygon"), ("natural", "water")]
            )
        }
        writer.relations([
            relation(100, [(10, "outer"), (11, "outer")]), relation(101, [(11, "outer"), (12, "inner")])
        ])
        try writer.finish()
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: try WaterScan(url: url).bodies()))
        XCTAssertTrue(mask.isWater(lat: 44.35, lon: 34.35), "the inner lake")
        XCTAssertFalse(mask.isWater(lat: 44.5, lon: 34.5), "its island")
    }

    func testALakeWhoseShoreHasNoRoleIsWet() throws {
        let mask = try lake(type: "multipolygon", island: [], members: [(10, ""), (11, "inner")], file: "bare")
        XCTAssertEqual(mask?.isWater(lat: 44.2, lon: 34.5), true)
        XCTAssertEqual(mask?.isWater(lat: 44.5, lon: 34.5), false)
    }

    func testAnOpenWayIsNoLake() throws {
        let url = directory.appendingPathComponent("open.osm.pbf"), writer = try PBFWriter(to: url)
        writer.nodes(corners.map { PBFNode(id: $0.0, lat: $0.1, lon: $0.2, tags: []) })
        writer.ways([PBFWay(id: 10, refs: [1, 2, 3, 4], tags: [("natural", "water")])])
        try writer.finish()
        XCTAssertTrue(try WaterScan(url: url).bodies().isEmpty)
    }

    /// - Parameter island: the nodes of its way, or none for a way that is not in the extract.
    private func lake(_ name: String, island: [Int64]) throws -> WaterBodies {
        let url = directory.appendingPathComponent("\(name).osm.pbf"), writer = try PBFWriter(to: url)
        writer.nodes(corners.map { PBFNode(id: $0.0, lat: $0.1, lon: $0.2, tags: []) })
        writer.ways(
            [PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: [])]
                + (island.isEmpty ? [] : [PBFWay(id: 11, refs: island, tags: [])])
        )
        writer.relations([
            PBFRelation(
                id: 100,
                members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "inner")],
                tags: [("type", "multipolygon"), ("natural", "water")]
            )
        ])
        try writer.finish()
        return try WaterScan(url: url).bodies()
    }

    func testARelationOfAnotherTypeIsNoWater() throws { XCTAssertNil(try lake(type: "site", island: [])) }

    func testAnIslandThatIsWaterItselfIsFilled() throws {
        let mask = try XCTUnwrap(lake(type: "multipolygon", island: [("natural", "water")]))
        XCTAssertTrue(mask.isWater(lat: 44.2, lon: 34.5))
        XCTAssertTrue(mask.isWater(lat: 44.5, lon: 34.5))
    }
}

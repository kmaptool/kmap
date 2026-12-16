import XCTest

@testable import kmap

final class WaterScanTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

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
        let url = directory.appendingPathComponent("lake.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        let corners: [(Int64, Double, Double)] = [
            (1, 44.1, 34.1), (2, 44.1, 34.9), (3, 44.9, 34.9), (4, 44.9, 34.1),
            (5, 44.3, 34.3), (6, 44.3, 34.7), (7, 44.7, 34.7), (8, 44.7, 34.3)
        ]
        writer.nodes(corners.map { PBFNode(id: $0.0, lat: $0.1, lon: $0.2, tags: []) })
        writer.ways([
            PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: [("natural", "water")]),
            PBFWay(id: 11, refs: [5, 6, 7, 8, 5], tags: [])
        ])
        writer.relations([
            PBFRelation(
                id: 100,
                members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "inner")],
                tags: [("type", "multipolygon"), ("natural", "water")]
            )
        ])
        try writer.finish()

        let bodies = try WaterScan.bodies(in: url, shouldStop: { false })
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
        XCTAssertTrue(mask.isWater(lat: 44.2, lon: 34.5), "the lake")
        XCTAssertFalse(mask.isWater(lat: 44.5, lon: 34.5), "the island")
    }

    func testAnExtractWithNoWaterFillsItsPart() throws {
        let url = directory.appendingPathComponent("dry.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 44.1, lon: 34.1, tags: [])])
        try writer.finish()

        let reached = Locked(0.0)
        let bodies = try WaterScan.bodies(
            in: url,
            progress: ProgressReport { at in reached.withLock { $0 = max($0, at) } }
        )
        XCTAssertTrue(bodies.isEmpty)
        XCTAssertEqual(reached.withLock { $0 }, 1, accuracy: 1e-12)
    }

    private func lake(type: String, island: [(String, String)]) throws -> WaterMask {
        let url = directory.appendingPathComponent("\(type)-\(island.count).osm.pbf")
        let writer = try PBFWriter(to: url)
        let corners: [(Int64, Double, Double)] = [
            (1, 44.1, 34.1), (2, 44.1, 34.9), (3, 44.9, 34.9), (4, 44.9, 34.1),
            (5, 44.3, 34.3), (6, 44.3, 34.7), (7, 44.7, 34.7), (8, 44.7, 34.3)
        ]
        writer.nodes(corners.map { PBFNode(id: $0.0, lat: $0.1, lon: $0.2, tags: []) })
        writer.ways([
            PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: []), PBFWay(id: 11, refs: [5, 6, 7, 8, 5], tags: island)
        ])
        writer.relations([
            PBFRelation(
                id: 100,
                members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "inner")],
                tags: [("type", type), ("natural", "water")]
            )
        ])
        try writer.finish()
        let bodies = try WaterScan.bodies(in: url, shouldStop: { false })
        return try XCTUnwrap(WaterMask(cellAt: 44, 34, water: bodies))
    }

    func testAnIslandThatIsWaterItselfIsFilled() throws {
        let mask = try lake(type: "multipolygon", island: [("natural", "water")])
        XCTAssertTrue(mask.isWater(lat: 44.2, lon: 34.5))
        XCTAssertTrue(mask.isWater(lat: 44.5, lon: 34.5))
    }
}

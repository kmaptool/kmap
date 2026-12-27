import XCTest

@testable import kmap

final class ContourLimitsTests: ReliefTestCase {
    func testOneMissingOutlineLeavesTheContoursWhole() async throws {
        let build = context(), limits = ContourLimits(context: build)
        let missing = await limits.outline()
        XCTAssertNil(missing)
        XCTAssertTrue(
            build.log.snapshot().contains { $0.severity == .warn && $0.text.hasPrefix("no outline for Here") }
        )
        try outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7)])
        let known = await ContourLimits(context: context()).outline()
        XCTAssertNotNil(known)
    }

    /// The ground of the other region would be cut away.
    func testOneMissingOutlineOf2LeavesTheContoursWhole() async throws {
        try outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7)])
        var recipe = context().recipe
        let alone = await ContourLimits(context: PipelineFixture.context(recipe, log: Log())).outline()
        XCTAssertNotNil(alone)
        recipe.extraRegions = [
            Region(id: "test/other", name: "Other", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
        ]
        let mask = await ContourLimits(context: PipelineFixture.context(recipe, log: Log())).outline()
        XCTAssertNil(mask)
    }

    func testAnExtractThatDoesNotReadCostsOnlyItsWater() async throws {
        let broken = try scratchFolder().appendingPathComponent("broken.osm.pbf")
        try FileTools.write(Data("not a pbf".utf8), to: broken)
        let build = context()
        let water = await ContourLimits(context: build).water(of: [broken, try lake("a.osm.pbf")], report: .silent)
        XCTAssertEqual(water.rings.count, 1)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("could not read the water of broken") })
    }

    /// The first multipolygon of each: the island is cut out of its own lake only.
    func testALakeOnTheIslandOfAnotherExtractStays() async throws {
        let water = await ContourLimits(context: context()).water(
            of: [
                try multipolygon(1, "a.osm.pbf", shore: (44.2, 34.2, 0.6), island: (44.4, 34.4, 0.2)),
                try multipolygon(2, "b.osm.pbf", shore: (44.45, 34.45, 0.1), island: (44.49, 34.49, 0.02))
            ],
            report: .silent
        )
        let mask = try XCTUnwrap(WaterMask(cellAt: 44, 34, water: water))
        XCTAssertTrue(mask.isWater(lat: 44.3, lon: 34.3), "the first lake")
        XCTAssertFalse(mask.isWater(lat: 44.42, lon: 34.42), "its island")
        XCTAssertTrue(mask.isWater(lat: 44.47, lon: 34.47), "the second lake")
        XCTAssertFalse(mask.isWater(lat: 44.5, lon: 34.5), "its island")
    }

    func testAStopEndsTheScanInSilence() async throws {
        let build = context()
        build.control.cancel()
        let water = await ContourLimits(context: build).water(of: [try lake("a.osm.pbf")], report: .silent)
        XCTAssertTrue(water.isEmpty)
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
    }

    private typealias Square = (lat: Double, lon: Double, side: Double)

    private func multipolygon(_ id: Int64, _ name: String, shore: Square, island: Square) throws -> URL {
        let url = try scratchFolder().appendingPathComponent(name), writer = try PBFWriter(to: url)
        writer.header()
        var nodes: [PBFNode] = []
        for square in [shore, island] {
            let north = square.lat + square.side, east = square.lon + square.side
            let corners = [(square.lat, square.lon), (square.lat, east), (north, east), (north, square.lon)]
            for (lat, lon) in corners {
                nodes.append(PBFNode(id: Int64(nodes.count + 1), lat: lat, lon: lon, tags: []))
            }
        }
        writer.nodes(nodes)
        writer.ways([
            PBFWay(id: 1, refs: [1, 2, 3, 4, 1], tags: []), PBFWay(id: 2, refs: [5, 6, 7, 8, 5], tags: [])
        ])
        let members = [PBFMember(kind: 1, ref: 1, role: "outer"), PBFMember(kind: 1, ref: 2, role: "inner")]
        writer.relations([PBFRelation(id: id, members: members, tags: [("type", "multipolygon"), ("natural", "water")])]
        )
        try writer.finish()
        return url
    }

    private func lake(_ name: String) throws -> URL {
        let url = try scratchFolder().appendingPathComponent(name), writer = try PBFWriter(to: url)
        writer.header()
        let corners = [(34.4, 44.4), (34.6, 44.4), (34.6, 44.6), (34.4, 44.6)]
        writer.nodes(
            corners.enumerated().map { PBFNode(id: Int64($0 + 1), lat: $1.1, lon: $1.0, tags: []) }
        )
        writer.ways([PBFWay(id: 1, refs: [1, 2, 3, 4, 1], tags: [("natural", "water")])])
        try writer.finish()
        return url
    }
}

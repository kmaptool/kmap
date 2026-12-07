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
        let mask = await limits.outline()
        XCTAssertNotNil(mask)
    }

    func testAnExtractThatDoesNotReadCostsOnlyItsWater() async throws {
        let broken = try scratchFolder().appendingPathComponent("broken.osm.pbf")
        try FileTools.write(Data("not a pbf".utf8), to: broken)
        let build = context()
        let water = await ContourLimits(context: build).water(of: [broken, try lake("a.osm.pbf")], report: .silent)
        XCTAssertEqual(water.rings.count, 1)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("could not read the water of broken") })
    }

    func testAStopEndsTheScanInSilence() async throws {
        let build = context()
        build.control.cancel()
        let water = await ContourLimits(context: build).water(of: [try lake("a.osm.pbf")], report: .silent)
        XCTAssertTrue(water.isEmpty)
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
    }

    private func lake(_ name: String) throws -> URL {
        let url = try scratchFolder().appendingPathComponent(name), writer = try PBFWriter(to: url)
        writer.header()
        let corners = [(34.4, 44.4), (34.6, 44.4), (34.6, 44.6), (34.4, 44.6)]
        writer.nodes(
            corners.enumerated().map { PBFWriter.Node(id: Int64($0 + 1), lat: $1.1, lon: $1.0, tags: []) }
        )
        writer.ways([PBFWriter.Way(id: 1, refs: [1, 2, 3, 4, 1], tags: [("natural", "water")])])
        try writer.finish()
        return url
    }
}

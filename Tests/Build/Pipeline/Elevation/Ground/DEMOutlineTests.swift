import XCTest

@testable import kmap

final class DEMOutlineTests: ReliefTestCase {
    func testTheLayerEndsAtTheOutline() async throws {
        let build = context(workRoot: try scratchFolder()), outline = Relief(build).outline
        Folders.ensure(build.recipe.workDirectory)
        try self.outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7)])
        await outline.write(log: build.log)
        let rings = try XCTUnwrap(PolyFile.outline(try String(contentsOf: outline.file, encoding: .utf8))?.rings)
        XCTAssertEqual(rings.map(\.points.count), [4])
    }

    /// It would count as separate ground.
    func testAHoleIsLeftOut() async throws {
        let build = context(workRoot: try scratchFolder()), outline = Relief(build).outline
        Folders.ensure(build.recipe.workDirectory)
        Folders.ensure(Paths.polyCache)
        let text = """
            here
            1
               34.3 44.3
               34.7 44.3
               34.7 44.7
               34.3 44.7
            END
            !2
               34.4 44.4
               34.6 44.4
               34.6 44.6
            END
            END
            """
        try FileTools.write(text, to: Paths.polyCache.appendingPathComponent("test-here.poly"))
        await outline.write(log: build.log)
        let rings = try XCTUnwrap(PolyFile.outline(try String(contentsOf: outline.file, encoding: .utf8))?.rings)
        XCTAssertEqual(rings.map(\.points.count), [5])
    }

    /// The layer would end at the outline of the other.
    func testARegionWithNoOutlineLeavesTheLayerWhole() async throws {
        let build = context(workRoot: try scratchFolder()), here = build.recipe.region
        try self.outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7)])
        let unknown = Region(id: "test/unknown", name: "", parentID: nil, pbfURL: nil, bbox: here.bbox, boxes: [])
        func outline(_ regions: [Region]) throws -> DEMOutline {
            DEMOutline(outlines: RegionOutlines(of: regions, log: build.log), workDirectory: try scratchFolder())
        }
        let partial = try outline([here, unknown]), known = try outline([here])
        await partial.write(log: build.log)
        XCTAssertFalse(FileTools.exists(partial.file))
        await known.write(log: build.log)
        XCTAssertTrue(FileTools.exists(known.file))
    }

    func testWithNoOutlineAnEarlierFileGoes() async throws {
        let build = context(workRoot: try scratchFolder()), outline = Relief(build).outline
        Folders.ensure(build.recipe.workDirectory)
        try FileTools.write("an earlier round", to: outline.file)
        await outline.write(log: build.log)
        XCTAssertFalse(FileTools.exists(outline.file))
    }
}

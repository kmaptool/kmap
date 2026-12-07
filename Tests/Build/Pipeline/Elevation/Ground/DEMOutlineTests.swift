import XCTest

@testable import kmap

final class DEMOutlineTests: ReliefTestCase {
    func testTheLayerEndsAtTheOutline() async throws {
        let build = context(workRoot: try scratchFolder()), outline = Relief(build.recipe).outline
        Paths.ensure(build.recipe.workDirectory)
        try self.outline([(34.3, 44.3), (34.7, 44.3), (34.7, 44.7)])
        await outline.write(log: build.log)
        let rings = try XCTUnwrap(RegionOutline.parse(try String(contentsOf: outline.file, encoding: .utf8)))
        XCTAssertEqual(rings.map(\.points.count), [4])
    }

    func testWithNoOutlineAnEarlierFileGoes() async throws {
        let build = context(workRoot: try scratchFolder()), outline = Relief(build.recipe).outline
        Paths.ensure(build.recipe.workDirectory)
        try FileTools.write("an earlier round", to: outline.file)
        await outline.write(log: build.log)
        XCTAssertFalse(FileTools.exists(outline.file))
    }
}

import XCTest

@testable import kmap

final class ExtractPinsTests: XCTestCase {
    func testABuildReadsTheExtractItStartedWith() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        let cache = try scratchFolder()
        let cached = cache.appendingPathComponent("region-a.osm.pbf")
        try FileTools.write(Data("old".utf8), to: cached)
        let pinned = try XCTUnwrap(ExtractPins(workDirectory: build.recipe.workDirectory).pin([cached]).first)
        XCTAssertNotEqual(pinned, cached)
        XCTAssertEqual(pinned.lastPathComponent, cached.lastPathComponent)

        let fresh = cache.appendingPathComponent("fresh")
        try FileTools.write(Data("new".utf8), to: fresh)
        try FileTools.replace(cached, with: fresh)
        XCTAssertEqual(try String(contentsOf: pinned, encoding: .utf8), "old")

        ExtractPins(workDirectory: build.recipe.workDirectory).release()
        XCTAssertFalse(FileTools.exists(pinned))
        XCTAssertEqual(try String(contentsOf: cached, encoding: .utf8), "new")
    }
}

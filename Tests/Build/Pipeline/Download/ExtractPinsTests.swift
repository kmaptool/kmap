import XCTest

@testable import kmap

final class ExtractPinsTests: XCTestCase {
    func testABuildReadsTheExtractItStartedWith() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        let cache = try scratchFolder()
        let cached = cache.appendingPathComponent("region-a.osm.pbf")
        try FileTools.write(Data("old".utf8), to: cached)
        let pins = ExtractPins(workDirectory: build.recipe.workDirectory)
        XCTAssertTrue(pins.pin(cached))
        let pinned = pins.held(cached)
        XCTAssertNotEqual(pinned, cached)
        XCTAssertEqual(pinned.lastPathComponent, cached.lastPathComponent)

        let fresh = cache.appendingPathComponent("fresh")
        try FileTools.write(Data("new".utf8), to: fresh)
        try FileReplacement.replace(cached, with: fresh)
        XCTAssertEqual(try String(contentsOf: pinned, encoding: .utf8), "old")

        XCTAssertTrue(pins.pin(cached))
        XCTAssertEqual(try String(contentsOf: pinned, encoding: .utf8), "new", "held again after a repair")

        pins.release()
        XCTAssertFalse(FileTools.exists(pinned))
        XCTAssertEqual(try String(contentsOf: cached, encoding: .utf8), "new")
    }

    /// Another kmap found it damaged.
    func testAnExtractThatIsGoneIsNotHeld() throws {
        let pins = ExtractPins(workDirectory: try scratchFolder())
        let cached = try scratchFolder().appendingPathComponent("region-a.osm.pbf")
        XCTAssertFalse(pins.pin(cached))
        XCTAssertEqual(pins.held(cached), cached)
    }

    #if !os(Windows)
    /// A hard link to the link would lead nowhere, or to the next copy.
    func testTheFileBehindALinkIsHeld() throws {
        let root = try scratchFolder(), cache = root.appendingPathComponent("cache"),
            pins = ExtractPins(workDirectory: root.appendingPathComponent("work/deep"))
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try FileTools.write("mine", to: root.appendingPathComponent("mine.osm.pbf"))
        let cached = cache.appendingPathComponent("region-a.osm.pbf")
        try FileManager.default.createSymbolicLink(atPath: cached.path, withDestinationPath: "../mine.osm.pbf")
        XCTAssertTrue(pins.pin(cached))
        XCTAssertEqual(FileTools.type(of: pins.held(cached)), .typeRegular)
        XCTAssertEqual(try String(contentsOf: pins.held(cached), encoding: .utf8), "mine")
    }
    #endif
}

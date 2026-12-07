import XCTest

@testable import kmap

final class OutputPlacementTests: XCTestCase {
    func testANewFolderTakesTheEarlierOnesPlaceAndNothingIsLeftBeside() throws {
        let folder = try scratchFolder()
        let build = PipelineFixture.context()
        let earlier = folder.appendingPathComponent("map.gmap", isDirectory: true)
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: earlier.appendingPathComponent("only-in-old"))
        let fresh = folder.appendingPathComponent("fresh", isDirectory: true)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        try Data("new".utf8).write(to: fresh.appendingPathComponent("only-in-new"))

        _ = try OutputPlacement(context: build).place([(fresh, earlier)])

        XCTAssertTrue(FileManager.default.fileExists(atPath: earlier.appendingPathComponent("only-in-new").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: earlier.appendingPathComponent("only-in-old").path))
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: folder.path),
            ["map.gmap"],
            "neither the new one's partial nor the earlier one set aside stays"
        )
    }

    func testANewOutputThatCannotBeWrittenLeavesTheEarlierOneWhole() throws {
        #if os(Windows)
        throw XCTSkip("a read-only folder still takes new files here")
        #else
        try XCTSkipIf(getuid() == 0, "root writes into a read-only folder")
        let folder = try scratchFolder()
        let build = PipelineFixture.context()
        let output = folder.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let earlier = output.appendingPathComponent("map.img")
        try Data("old".utf8).write(to: earlier)
        let fresh = folder.appendingPathComponent("fresh.img")
        try Data("new".utf8).write(to: fresh)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: output.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: output.path) }

        XCTAssertThrowsError(try OutputPlacement(context: build).place([(fresh, earlier)]))
        XCTAssertEqual(try Data(contentsOf: earlier), Data("old".utf8))
        XCTAssertEqual(try Data(contentsOf: fresh), Data("new".utf8), "the new map is not lost either")
        #endif
    }

    /// A receiver would show the new first part beside the old second.
    func testASetIsPutInWholeOrNotAtAll() throws {
        let folder = try scratchFolder()
        let build = PipelineFixture.context()
        let first = folder.appendingPathComponent("p1.img")
        let second = folder.appendingPathComponent("p2.img")
        try Data("old 1".utf8).write(to: first)
        try Data("old 2".utf8).write(to: second)
        let fresh = folder.appendingPathComponent("fresh-1.img")
        try Data("new 1".utf8).write(to: fresh)
        let missing = folder.appendingPathComponent("never-made.img")

        XCTAssertThrowsError(try OutputPlacement(context: build).place([(fresh, first), (missing, second)]))

        XCTAssertEqual(try Data(contentsOf: first), Data("old 1".utf8))
        XCTAssertEqual(try Data(contentsOf: second), Data("old 2".utf8))
        XCTAssertEqual(try Data(contentsOf: fresh), Data("new 1".utf8), "the new part goes back")
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)),
            ["p1.img", "p2.img", "fresh-1.img"]
        )
    }
}

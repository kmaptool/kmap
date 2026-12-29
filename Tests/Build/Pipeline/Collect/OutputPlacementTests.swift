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

    private func placement(_ unfinished: UnfinishedFiles = UnfinishedFiles()) -> OutputPlacement {
        OutputPlacement(
            context: PipelineFixture.context(),
            unfinished: unfinished,
            isSameDisk: { _, _ in false }
        )
    }

    func testAMapIsCopiedToAnotherDiskAndItsSourceRemoved() throws {
        let folder = try scratchFolder()
        let (fresh, output) = (folder.appendingPathComponent("fresh.img"), folder.appendingPathComponent("map.img"))
        try FileTools.write("map", to: fresh)
        _ = try placement().place([(fresh, output)])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["map.img"])
        XCTAssertEqual(try String(contentsOf: output, encoding: .utf8), "map")
    }

    func testAStopBeforeTheMapIsInPlaceStopsTheBuild() throws {
        for isSameDisk in [true, false] {
            let folder = try scratchFolder(), build = PipelineFixture.context()
            let (fresh, output) = (folder.appendingPathComponent("fresh.img"), folder.appendingPathComponent("map.img"))
            try FileTools.write("map", to: fresh)
            build.control.cancel()
            let placement = OutputPlacement(context: build, isSameDisk: { _, _ in isSameDisk })
            XCTAssertThrowsError(try placement.place([(fresh, output)])) { XCTAssertTrue($0 is CancellationError) }
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["fresh.img"])
        }
    }

    func testTheOnlyCopyOfAMapHasNoNameThatIsSwept() throws {
        let folder = try scratchFolder(), work = folder.appendingPathComponent("work")
        let build = PipelineFixture.context()
        Folders.ensure(work)
        let fresh = work.appendingPathComponent("fresh.img"), gone = work.appendingPathComponent("gone.img")
        try FileTools.write("map", to: fresh)
        let placement = OutputPlacement(context: build) { source, _ in
            // The first is moved by now and cannot be moved back.
            if source == gone { FileTools.removeIfPresent(work) }
            return true
        }
        let outputs = ["p1.img", "p2.img"].map { folder.appendingPathComponent($0) }
        XCTAssertThrowsError(try placement.place([(fresh, outputs[0]), (gone, outputs[1])]))
        let left = try XCTUnwrap(try FolderListing.entries(of: folder).first)
        XCTAssertEqual(try String(contentsOf: left, encoding: .utf8), "map")
        XCTAssertFalse(SideNames.isCopy(left.lastPathComponent))
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains(left.lastPathComponent) })
    }

    func testAFailedCopyLeavesNothingAndKeepsTheSources() throws {
        let folder = try scratchFolder()
        let fresh = folder.appendingPathComponent("fresh.img")
        try FileTools.write("map", to: fresh)
        let gone = folder.appendingPathComponent("gone.img")
        let outputs = ["p1.img", "p2.img"].map { folder.appendingPathComponent($0) }
        XCTAssertThrowsError(try placement().place([(fresh, outputs[0]), (gone, outputs[1])]))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["fresh.img"])
    }

    func testACopyTheProgramEndsUnderIsNotMade() throws {
        let folder = try scratchFolder()
        let fresh = folder.appendingPathComponent("fresh.img")
        try FileTools.write("map", to: fresh)
        let unfinished = UnfinishedFiles()
        unfinished.removeAll()
        XCTAssertThrowsError(
            try placement(unfinished).place([(fresh, folder.appendingPathComponent("map.img"))])
        ) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["fresh.img"])
    }

    /// Its copy is removed by the code that ends the program.
    func testASetTheProgramEndsUnderIsNotPutIn() throws {
        let folder = try scratchFolder(), unfinished = UnfinishedFiles()
        let sources = ["a.img", "b.img"].map { folder.appendingPathComponent($0) }
        for source in sources { try FileTools.write(source.lastPathComponent, to: source) }
        let placement = OutputPlacement(context: PipelineFixture.context(), unfinished: unfinished) { source, _ in
            // The first is copied by now, the second is moved.
            guard source.lastPathComponent == "b.img" else { return false }
            unfinished.removeAll()
            return true
        }
        let outputs = ["p1.img", "p2.img"].map { folder.appendingPathComponent($0) }
        XCTAssertThrowsError(try placement.place([(sources[0], outputs[0]), (sources[1], outputs[1])])) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["a.img", "b.img"])
    }

    #if !os(Windows)
    /// On the same disk a map of any size is moved, not copied.
    func testAMapIsMovedWithinADisk() throws {
        let folder = try scratchFolder()
        let (fresh, output) = (folder.appendingPathComponent("fresh.img"), folder.appendingPathComponent("map.img"))
        try FileTools.write("map", to: fresh)
        func number(_ file: URL) throws -> Int? {
            try FileManager.default.attributesOfItem(atPath: file.path)[.systemFileNumber] as? Int
        }
        let before = try number(fresh)
        _ = try OutputPlacement(context: PipelineFixture.context()).place([(fresh, output)])
        XCTAssertEqual(try number(output), before)
        XCTAssertFalse(FileTools.exists(fresh))
    }
    #endif
}

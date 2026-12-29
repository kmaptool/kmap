import XCTest

@testable import kmap

final class FileReplacementTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("filewrite-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { [dir] in try? FileManager.default.removeItem(at: dir!) }
    }

    func testAReplacedFolderIsTheNewOneWholeAndNothingStaysBeside() throws {
        let tool = dir.appendingPathComponent("tool", isDirectory: true)
        try FileManager.default.createDirectory(at: tool, withIntermediateDirectories: true)
        try FileTools.write("old", to: tool.appendingPathComponent("only-in-old"))
        let fresh = dir.appendingPathComponent("tool.new", isDirectory: true)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        try FileTools.write("new", to: fresh.appendingPathComponent("only-in-new"))

        try FileReplacement.replace(tool, with: fresh)

        XCTAssertEqual(FolderListing.contents(of: tool).map(\.lastPathComponent), ["only-in-new"])
        XCTAssertEqual(FolderListing.contents(of: dir).map(\.lastPathComponent), ["tool"])
    }

    func testANewOneThatDoesNotArriveLeavesTheEarlierInItsPlace() throws {
        let file = dir.appendingPathComponent("pack.zip")
        try FileTools.write("old", to: file)

        XCTAssertThrowsError(try FileReplacement.replace(file, with: dir.appendingPathComponent("missing")))

        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "old")
        XCTAssertEqual(FolderListing.contents(of: dir).map(\.lastPathComponent), ["pack.zip"])
    }

    #if canImport(Darwin)
    /// A file that a person renamed so.
    func testAFileThatCannotBeReplacedLeavesAnOldOneBeside() throws {
        let file = dir.appendingPathComponent("pack.zip"), fresh = dir.appendingPathComponent("fresh")
        try FileTools.write("locked", to: file)
        try FileTools.write("a person's", to: SideNames.aside(file))
        try FileTools.write("new", to: fresh)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file.path) }
        XCTAssertThrowsError(try FileReplacement.replace(file, with: fresh))
        XCTAssertEqual(try String(contentsOf: SideNames.aside(file), encoding: .utf8), "a person's")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "locked")
    }
    #endif

    func testASetWhoseLastOneDoesNotArriveLeavesEveryEarlierOneInItsPlace() throws {
        let first = dir.appendingPathComponent("a")
        let second = dir.appendingPathComponent("b")
        try FileTools.write("old a", to: first)
        try FileTools.write("old b", to: second)
        let fresh = dir.appendingPathComponent("a.new")
        try FileTools.write("new a", to: fresh)

        XCTAssertThrowsError(
            try FileReplacement.replace([(first, fresh), (second, dir.appendingPathComponent("missing"))])
        )

        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "old a")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "old b")
        XCTAssertEqual(try String(contentsOf: fresh, encoding: .utf8), "new a")
        XCTAssertEqual(Set(FolderListing.contents(of: dir).map(\.lastPathComponent)), ["a", "b", "a.new"])
    }

    func testReplacingWhereNothingWasJustPutsTheNewOneIn() throws {
        let fresh = dir.appendingPathComponent("fresh")
        try FileTools.write("new", to: fresh)
        try FileReplacement.replace(dir.appendingPathComponent("first"), with: fresh)
        XCTAssertEqual(FolderListing.contents(of: dir).map(\.lastPathComponent), ["first"])
    }

    #if !os(Windows)
    func testALinkToNothingIsReplacedToo() throws {
        let tool = dir.appendingPathComponent("jdk"), fresh = dir.appendingPathComponent("jdk-new", isDirectory: true)
        let gone = dir.appendingPathComponent("gone")
        for isLeft in [false, true] {
            FileTools.removeIfPresent(tool)
            try FileManager.default.createSymbolicLink(at: tool, withDestinationURL: gone)
            if isLeft {
                try FileTools.move(tool, to: SideNames.aside(tool))
                FileReplacement.settle([tool])
                XCTAssertEqual(FileTools.type(of: tool), .typeSymbolicLink, "put back")
            }
            Folders.ensure(fresh)
            try FileReplacement.replace(tool, with: fresh)
            XCTAssertTrue(FileTools.isDirectoryItself(tool))
            XCTAssertEqual(FolderListing.contents(of: dir).map(\.lastPathComponent), ["jdk"])
        }
    }
    #endif

    func testAFileDoesNotReplaceAFolder() throws {
        let root = try scratchFolder(), folder = root.appendingPathComponent("d"),
            fresh = root.appendingPathComponent("f")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileTools.write("kept", to: folder.appendingPathComponent("inside"))
        try FileTools.write("fresh", to: fresh)
        XCTAssertThrowsError(try FileReplacement.replace(folder, with: fresh)) { XCTAssertTrue($0 is FolderInTheWay) }
        XCTAssertThrowsError(try PBFWriter(to: folder)) { XCTAssertTrue($0 is FolderInTheWay) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["inside"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted(), ["d", "f"])
    }

    #if os(Linux)
    private func otherVolume() throws -> URL {
        let disk = URL(fileURLWithPath: "/dev/shm/kmap-\(UUID().uuidString)")
        try XCTSkipIf((try? Folders.make(disk)) == nil || Volume.same(disk, dir), "1 volume only")
        addTeardownBlock { FileTools.removeIfPresent(disk) }
        return disk
    }

    func testASetFromAnotherVolumeTakesThePlaceToo() throws {
        let disk = try otherVolume(), names = ["lib/a", "a.jar"]
        for (folder, text) in [(dir!, "old"), (disk, "new")] {
            Folders.ensure(folder.appendingPathComponent("lib"))
            for name in names { try FileTools.write(text, to: folder.appendingPathComponent(name)) }
        }
        func pair(_ name: String) -> (destination: URL, fresh: URL) {
            (dir.appendingPathComponent(name), disk.appendingPathComponent(name))
        }
        XCTAssertThrowsError(try FileReplacement.replace([pair("lib"), pair("missing")]))
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("lib/a"), encoding: .utf8), "old")
        try FileReplacement.replace([pair("lib"), pair("a.jar")])
        for name in names {
            XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8), "new", name)
        }
        XCTAssertEqual(Set(FolderListing.contents(of: dir).map(\.lastPathComponent)), ["lib", "a.jar"])
        XCTAssertEqual(FolderListing.contents(of: disk).count, 0)
    }

    func testAFileFromAnotherVolumeTakesThePlaceToo() throws {
        let disk = try otherVolume()
        let file = dir.appendingPathComponent("a.jar"), fresh = disk.appendingPathComponent("a.jar")
        try FileTools.write("old", to: file)
        try FileTools.write("new", to: fresh)
        try FileReplacement.replace(file, with: fresh)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "new")
        XCTAssertFalse(FileTools.exists(fresh))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["a.jar"])
    }
    #endif
}

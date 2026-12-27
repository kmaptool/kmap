import XCTest

@testable import kmap

final class FileWriteTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("filewrite-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { [dir] in try? FileManager.default.removeItem(at: dir!) }
    }

    func testTextComesBackAsWrittenAndReplacesWhatWasThere() throws {
        let file = dir.appendingPathComponent("lines")
        try FileTools.write("first\n", to: file)
        try FileTools.write("second: \u{439}\u{446}\n", to: file)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "second: \u{439}\u{446}\n")
        XCTAssertEqual(FileTools.contents(of: dir).map(\.lastPathComponent), ["lines"], "no temporary file left")
    }

    func testDataComesBackByteForByte() throws {
        let file = dir.appendingPathComponent("blob.bin")
        let bytes = Data((0..<70_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try FileTools.write(bytes, to: file)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testAWriteIntoAMissingFolderIsRefused() {
        let file = dir.appendingPathComponent("nowhere/lines")
        XCTAssertThrowsError(try FileTools.write("x", to: file))
        XCTAssertFalse(FileTools.exists(file))
    }

    /// A full disk is recognised by it.
    func testAFileThatCannotBeMadeTellsWhy() {
        let file = dir.appendingPathComponent("nowhere/part")
        XCTAssertThrowsError(try FileTools.openForWriting(file)) {
            XCTAssertNotEqual(($0 as NSError).code, CocoaError.fileWriteUnknown.rawValue, "\($0)")
        }
    }

    func testAWriteThroughAPartLeavesNoPart() throws {
        let folder = try scratchFolder(), file = folder.appendingPathComponent("a"),
            part = folder.appendingPathComponent("p")
        for text in ["one", "two"] {
            try FileTools.write(Data(text.utf8), to: file, through: part)
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), text)
        }
        XCTAssertEqual(FileTools.contents(of: folder).map(\.lastPathComponent), ["a"])
        let folderInTheWay = folder.appendingPathComponent("b")
        Paths.ensure(folderInTheWay.appendingPathComponent("c"))
        XCTAssertThrowsError(try FileTools.write(Data(), to: folderInTheWay, through: part))
        XCTAssertFalse(FileTools.exists(part))
    }

    func testRenameRefusesAnOccupiedDestination() throws {
        let a = dir.appendingPathComponent("a"), b = dir.appendingPathComponent("b")
        try FileTools.write("a", to: a)
        try FileTools.rename(a, to: b)
        XCTAssertFalse(FileTools.exists(a))
        try FileTools.write("again", to: a)
        XCTAssertThrowsError(try FileTools.rename(a, to: b))
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "a")
    }

    func testMoveRefusesAnOccupiedDestination() throws {
        let a = dir.appendingPathComponent("a"), b = dir.appendingPathComponent("b")
        try FileTools.write("a", to: a)
        try FileTools.move(a, to: b)
        XCTAssertFalse(FileTools.exists(a))
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "a")
        try FileTools.write("again", to: a)
        XCTAssertThrowsError(try FileTools.move(a, to: b))
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "a", "the occupant is untouched")
    }

    func testRemoveTakesAWholeTreeAndSaysSoForNothing() throws {
        let tree = dir.appendingPathComponent("tree", isDirectory: true)
        let deep = tree.appendingPathComponent("a/b", isDirectory: true)
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        try FileTools.write("leaf", to: deep.appendingPathComponent("leaf"))
        try FileTools.write("top", to: tree.appendingPathComponent("top"))
        try FileTools.remove(tree)
        XCTAssertFalse(FileTools.exists(tree))
        XCTAssertThrowsError(try FileTools.remove(tree), "nothing there to remove")
        FileTools.removeIfPresent(tree)
    }

    func testAReplacedFolderIsTheNewOneWholeAndNothingStaysBeside() throws {
        let tool = dir.appendingPathComponent("tool", isDirectory: true)
        try FileManager.default.createDirectory(at: tool, withIntermediateDirectories: true)
        try FileTools.write("old", to: tool.appendingPathComponent("only-in-old"))
        let fresh = dir.appendingPathComponent("tool.new", isDirectory: true)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        try FileTools.write("new", to: fresh.appendingPathComponent("only-in-new"))

        try FileTools.replace(tool, with: fresh)

        XCTAssertEqual(FileTools.contents(of: tool).map(\.lastPathComponent), ["only-in-new"])
        XCTAssertEqual(FileTools.contents(of: dir).map(\.lastPathComponent), ["tool"])
    }

    func testANewOneThatDoesNotArriveLeavesTheEarlierInItsPlace() throws {
        let file = dir.appendingPathComponent("pack.zip")
        try FileTools.write("old", to: file)

        XCTAssertThrowsError(try FileTools.replace(file, with: dir.appendingPathComponent("missing")))

        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "old")
        XCTAssertEqual(FileTools.contents(of: dir).map(\.lastPathComponent), ["pack.zip"])
    }

    #if canImport(Darwin)
    /// The one renamed so by a person.
    func testAFileThatCannotBeReplacedLeavesAnOldOneBeside() throws {
        let file = dir.appendingPathComponent("pack.zip"), fresh = dir.appendingPathComponent("fresh")
        try FileTools.write("locked", to: file)
        try FileTools.write("a person's", to: FileTools.setAside(file))
        try FileTools.write("new", to: fresh)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file.path) }
        XCTAssertThrowsError(try FileTools.replace(file, with: fresh))
        XCTAssertEqual(try String(contentsOf: FileTools.setAside(file), encoding: .utf8), "a person's")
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
            try FileTools.replace([(first, fresh), (second, dir.appendingPathComponent("missing"))])
        )

        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "old a")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "old b")
        XCTAssertEqual(try String(contentsOf: fresh, encoding: .utf8), "new a")
        XCTAssertEqual(Set(FileTools.contents(of: dir).map(\.lastPathComponent)), ["a", "b", "a.new"])
    }

    func testReplacingWhereNothingWasJustPutsTheNewOneIn() throws {
        let fresh = dir.appendingPathComponent("fresh")
        try FileTools.write("new", to: fresh)
        try FileTools.replace(dir.appendingPathComponent("first"), with: fresh)
        XCTAssertEqual(FileTools.contents(of: dir).map(\.lastPathComponent), ["first"])
    }

    #if !os(Windows)
    func testALinkToNothingIsReplacedToo() throws {
        let tool = dir.appendingPathComponent("jdk"), fresh = dir.appendingPathComponent("jdk-new", isDirectory: true)
        let gone = dir.appendingPathComponent("gone")
        for isLeft in [false, true] {
            FileTools.removeIfPresent(tool)
            try FileManager.default.createSymbolicLink(at: tool, withDestinationURL: gone)
            if isLeft {
                try FileTools.move(tool, to: FileTools.setAside(tool))
                FileTools.settleSetAside(of: [tool])
                XCTAssertEqual(FileTools.type(of: tool), .typeSymbolicLink, "put back")
            }
            Paths.ensure(fresh)
            try FileTools.replace(tool, with: fresh)
            XCTAssertTrue(FileTools.isDirectoryItself(tool))
            XCTAssertEqual(FileTools.contents(of: dir).map(\.lastPathComponent), ["jdk"])
        }
    }
    #endif

    #if os(Linux)
    private func otherVolume() throws -> URL {
        let disk = URL(fileURLWithPath: "/dev/shm/kmap-\(UUID().uuidString)")
        try XCTSkipIf((try? Paths.make(disk)) == nil || FileTools.sameVolume(disk, dir), "1 volume only")
        addTeardownBlock { FileTools.removeIfPresent(disk) }
        return disk
    }

    func testASetFromAnotherVolumeTakesThePlaceToo() throws {
        let disk = try otherVolume(), names = ["lib/a", "a.jar"]
        for (folder, text) in [(dir!, "old"), (disk, "new")] {
            Paths.ensure(folder.appendingPathComponent("lib"))
            for name in names { try FileTools.write(text, to: folder.appendingPathComponent(name)) }
        }
        func pair(_ name: String) -> (destination: URL, fresh: URL) {
            (dir.appendingPathComponent(name), disk.appendingPathComponent(name))
        }
        XCTAssertThrowsError(try FileTools.replace([pair("lib"), pair("missing")]))
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("lib/a"), encoding: .utf8), "old")
        try FileTools.replace([pair("lib"), pair("a.jar")])
        for name in names {
            XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8), "new", name)
        }
        XCTAssertEqual(Set(FileTools.contents(of: dir).map(\.lastPathComponent)), ["lib", "a.jar"])
        XCTAssertEqual(FileTools.contents(of: disk).count, 0)
    }

    func testAFileFromAnotherVolumeTakesThePlaceToo() throws {
        let disk = try otherVolume()
        let file = dir.appendingPathComponent("a.jar"), fresh = disk.appendingPathComponent("a.jar")
        try FileTools.write("old", to: file)
        try FileTools.write("new", to: fresh)
        try FileTools.replace(file, with: fresh)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "new")
        XCTAssertFalse(FileTools.exists(fresh))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["a.jar"])
    }
    #endif

    func testACopyIsKnownByItsName() {
        let copy = FileTools.copy(of: dir.appendingPathComponent("map.img")).lastPathComponent
        XCTAssertTrue(copy.hasPrefix("map.img.") && FileTools.isCopy(copy), copy)
        for name in ["map.kmap-new", "map.img.mine.kmap-new", "map.img1a2b3c4d.kmap-new", "map.img.1a2b3c4d.new"] {
            XCTAssertFalse(FileTools.isCopy(name), name)
        }
    }

    func testAStoppableCopyIsTheWholeTreeOrFails() throws {
        let source = dir.appendingPathComponent("a.gmap"), inner = source.appendingPathComponent("Product1")
        let content = Data((0..<20 << 20).map { UInt8(truncatingIfNeeded: $0 / 7) })
        Paths.ensure(inner)
        try FileTools.write(content, to: inner.appendingPathComponent("x.img"))
        try FileTools.write("", to: source.appendingPathComponent("info.xml"))
        let copy = dir.appendingPathComponent("b.gmap")
        try FileTools.copy(source, to: copy, shouldStop: { false })
        XCTAssertEqual(try Data(contentsOf: copy.appendingPathComponent("Product1/x.img")), content)
        XCTAssertEqual(try Data(contentsOf: copy.appendingPathComponent("info.xml")), Data())
        XCTAssertThrowsError(try FileTools.copy(source, to: copy, shouldStop: { false }), "it is there")
        var asked = 0
        let part = dir.appendingPathComponent("part")
        XCTAssertThrowsError(
            try FileTools.copy(inner.appendingPathComponent("x.img"), to: part) {
                asked += 1
                return asked == 2
            }
        ) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(FileTools.size(of: part), 8 << 20)
    }

    func testANewFileIsMadeOnlyWhereThereIsNone() throws {
        let file = dir.appendingPathComponent("new")
        try FileTools.makeNew(file)
        XCTAssertEqual(try Data(contentsOf: file), Data())
        try FileTools.write("text", to: file)
        XCTAssertThrowsError(try FileTools.makeNew(file))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "text")
    }

    func testAFileDoesNotReplaceAFolder() throws {
        let root = try scratchFolder(), folder = root.appendingPathComponent("d"),
            fresh = root.appendingPathComponent("f")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileTools.write("kept", to: folder.appendingPathComponent("inside"))
        try FileTools.write("fresh", to: fresh)
        XCTAssertThrowsError(try FileTools.replace(folder, with: fresh)) { XCTAssertTrue($0 is FolderInTheWay) }
        XCTAssertThrowsError(try PBFWriter(to: folder)) { XCTAssertTrue($0 is FolderInTheWay) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["inside"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted(), ["d", "f"])
    }
}

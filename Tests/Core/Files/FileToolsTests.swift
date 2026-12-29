import XCTest

@testable import kmap

#if os(Windows)
import WinSDK
#endif

final class FileToolsTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func write(_ name: String, bytes: Int = 0) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileTools.write(Data(count: bytes), to: url)
        return url
    }

    func testSizeAndExistenceAnswerZeroAndFalseForSomethingAbsent() throws {
        let absent = directory.appendingPathComponent("nothing")
        XCTAssertFalse(FileTools.exists(absent))
        XCTAssertEqual(FileTools.size(of: absent), 0)
        XCTAssertNil(FileTools.modified(of: absent))

        let real = try write("real.bin", bytes: 1234)
        XCTAssertTrue(FileTools.exists(real))
        XCTAssertEqual(FileTools.size(of: real), 1234)
        XCTAssertNotNil(FileTools.modified(of: real))
    }

    #if !os(Windows)
    /// A read goes through it.
    func testTheSizeAndTheDateAreThoseOfTheFileThatALinkLeadsTo() throws {
        let real = try write("real.bin", bytes: 1234), link = directory.appendingPathComponent("link")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try FileDates.setModified(real, to: date)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        XCTAssertEqual(FileTools.size(of: link), 1234)
        XCTAssertEqual(FileTools.modified(of: link), date)
        FileTools.removeIfPresent(real)
        XCTAssertEqual(FileTools.size(of: link), 0)
        XCTAssertNil(FileTools.modified(of: link))
    }

    #endif

    func testRemovingSomethingAbsentIsNotAnError() {
        FileTools.removeIfPresent(directory.appendingPathComponent("absent"))
    }

    func testCopyingMakesASecondFileAndRefusesToOverwriteOne() throws {
        let source = directory.appendingPathComponent("a.txt")
        let copy = directory.appendingPathComponent("b.txt")
        try FileTools.write("hello", to: source)
        try FileTools.copy(source, to: copy)
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "hello")
        XCTAssertTrue(FileTools.exists(source))
        XCTAssertThrowsError(try FileTools.copy(source, to: copy))
    }

    func testOpeningForWritingCreatesAppendsOrStartsOver() throws {
        let url = directory.appendingPathComponent("stream.txt")
        let first = try FileTools.openForWriting(url)
        try first.write(contentsOf: Data("one".utf8))
        try first.close()
        let second = try FileTools.openForWriting(url)
        try second.write(contentsOf: Data("two".utf8))
        try second.close()
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "onetwo")
        let fresh = try FileTools.openForWriting(url, appending: false)
        try fresh.write(contentsOf: Data("x".utf8))
        try fresh.close()
        // Without appending nothing of "onetwo" stays.
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "x")
    }

    func testTheTypeIsTheItemsOwnAndALinkIsNotFollowed() throws {
        let file = try write("a.txt", bytes: 3)
        XCTAssertEqual(FileTools.type(of: file), .typeRegular)
        XCTAssertEqual(FileTools.type(of: directory), .typeDirectory)
        XCTAssertNil(FileTools.type(of: directory.appendingPathComponent("absent")))
        XCTAssertTrue(FileTools.isRegularFile(file))
        XCTAssertFalse(FileTools.isRegularFile(directory))
        XCTAssertTrue(FileTools.isDirectoryItself(directory))
        XCTAssertFalse(FileTools.isDirectoryItself(file))
        #if !os(Windows)
        let link = directory.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: directory)
        XCTAssertEqual(FileTools.type(of: link), .typeSymbolicLink)
        #endif
    }

    #if os(Windows)
    /// URL resource values trap on Windows on a file of 2 to 4 GB.
    func testAFileOfSeveralGigabytesIsAnsweredFor() throws {
        let big = try write("big.img")
        try Self.makeSparse(big, size: 2_500_000_000)
        XCTAssertEqual(FileTools.size(of: big), 2_500_000_000)
        XCTAssertEqual(FileTools.type(of: big), .typeRegular)
        XCTAssertNotNil(FileTools.modified(of: big))
        XCTAssertEqual(FolderListing.allFiles(under: directory).map(\.lastPathComponent), ["big.img"])
        XCTAssertTrue(FileTools.isRegularFile(big))
        XCTAssertFalse(FileTools.isDirectoryItself(big))
    }

    /// Nothing is written, so it takes no disk space.
    private static func makeSparse(_ url: URL, size: Int64) throws {
        let handle = url.nativePath.withCString(encodedAs: UTF16.self) {
            CreateFileW($0, DWORD(GENERIC_WRITE), 0, nil, DWORD(OPEN_EXISTING), DWORD(FILE_ATTRIBUTE_NORMAL), nil)
        }
        guard let handle, handle != INVALID_HANDLE_VALUE else { throw CocoaError(.fileWriteUnknown) }
        defer { CloseHandle(handle) }
        // FSCTL_SET_SPARSE.
        var returned: DWORD = 0
        var end = LARGE_INTEGER()
        end.QuadPart = size
        guard DeviceIoControl(handle, 0x0009_00C4, nil, 0, nil, 0, &returned, nil),
            SetFilePointerEx(handle, end, nil, DWORD(FILE_BEGIN)),
            SetEndOfFile(handle)
        else { throw CocoaError(.fileWriteUnknown) }
    }
    #endif

    /// Foundation caches the first result in the URL.
    func testAFolderIsLookedAtAnew() throws {
        let place = try scratchFolder().appendingPathComponent("place")
        Folders.ensure(place)
        XCTAssertTrue(FileTools.isDirectoryItself(place))
        try FileTools.remove(place)
        try FileTools.write("a file", to: place)
        XCTAssertFalse(FileTools.isDirectoryItself(place))
    }

    func testTextComesBackAsWrittenAndReplacesWhatWasThere() throws {
        let file = directory.appendingPathComponent("lines")
        try FileTools.write("first\n", to: file)
        try FileTools.write("second: \u{439}\u{446}\n", to: file)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "second: \u{439}\u{446}\n")
        XCTAssertEqual(
            FolderListing.contents(of: directory).map(\.lastPathComponent),
            ["lines"],
            "no temporary file left"
        )
    }

    func testDataComesBackByteForByte() throws {
        let file = directory.appendingPathComponent("blob.bin")
        let bytes = Data((0..<70_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try FileTools.write(bytes, to: file)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testAWriteIntoAMissingFolderIsRefused() {
        let file = directory.appendingPathComponent("nowhere/lines")
        XCTAssertThrowsError(try FileTools.write("x", to: file))
        XCTAssertFalse(FileTools.exists(file))
    }

    /// A full disk is recognised by it.
    func testAFileThatCannotBeMadeTellsWhy() {
        let file = directory.appendingPathComponent("nowhere/part")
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
        XCTAssertEqual(FolderListing.contents(of: folder).map(\.lastPathComponent), ["a"])
        let folderInTheWay = folder.appendingPathComponent("b")
        Folders.ensure(folderInTheWay.appendingPathComponent("c"))
        XCTAssertThrowsError(try FileTools.write(Data(), to: folderInTheWay, through: part))
        XCTAssertFalse(FileTools.exists(part))
    }

    func testRenameRefusesAnOccupiedDestination() throws {
        let a = directory.appendingPathComponent("a"), b = directory.appendingPathComponent("b")
        try FileTools.write("a", to: a)
        try FileTools.rename(a, to: b)
        XCTAssertFalse(FileTools.exists(a))
        try FileTools.write("again", to: a)
        XCTAssertThrowsError(try FileTools.rename(a, to: b))
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "a")
    }

    func testMoveRefusesAnOccupiedDestination() throws {
        let a = directory.appendingPathComponent("a"), b = directory.appendingPathComponent("b")
        try FileTools.write("a", to: a)
        try FileTools.move(a, to: b)
        XCTAssertFalse(FileTools.exists(a))
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "a")
        try FileTools.write("again", to: a)
        XCTAssertThrowsError(try FileTools.move(a, to: b))
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "a", "the occupant is untouched")
    }

    func testRemoveTakesAWholeTreeAndSaysSoForNothing() throws {
        let tree = directory.appendingPathComponent("tree", isDirectory: true)
        let deep = tree.appendingPathComponent("a/b", isDirectory: true)
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        try FileTools.write("leaf", to: deep.appendingPathComponent("leaf"))
        try FileTools.write("top", to: tree.appendingPathComponent("top"))
        try FileTools.remove(tree)
        XCTAssertFalse(FileTools.exists(tree))
        XCTAssertThrowsError(try FileTools.remove(tree), "nothing there to remove")
        FileTools.removeIfPresent(tree)
    }

    func testANewFileIsMadeOnlyWhereThereIsNone() throws {
        let file = directory.appendingPathComponent("new")
        try FileTools.makeNew(file)
        XCTAssertEqual(try Data(contentsOf: file), Data())
        try FileTools.write("text", to: file)
        XCTAssertThrowsError(try FileTools.makeNew(file))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "text")
    }

    func testACopyOfALinkIsACopyOfWhatItLeadsTo() throws {
        let inner = directory.appendingPathComponent("inner", isDirectory: true)
        Folders.ensure(inner)
        try FileTools.write("text", to: directory.appendingPathComponent("a.txt"))
        try FileTools.write("text", to: inner.appendingPathComponent("b.txt"))
        let place = try scratchFolder()
        for (name, content) in [("a.txt", ""), ("inner", "/b.txt")] {
            let link = directory.appendingPathComponent("link-" + name), copy = place.appendingPathComponent(name)
            do {
                try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: name)
            } catch {
                throw XCTSkip("no right to make a link")
            }
            try FileTools.copy(link, to: copy)
            XCTAssertNotEqual(FileTools.type(of: copy), .typeSymbolicLink, name)
            XCTAssertEqual(try String(contentsOf: URL(fileURLWithPath: copy.path + content), encoding: .utf8), "text")
        }
    }

    #if !os(Windows)
    func testALinkThatLeadsNowhereIsNotCopied() throws {
        let link = directory.appendingPathComponent("link"), copy = directory.appendingPathComponent("copy")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "no")
        XCTAssertThrowsError(try FileTools.copy(link, to: copy))
        XCTAssertNil(FileTools.type(of: copy))
    }
    #endif

    func testAnErrorOfAnOpenFileNamesItsPath() {
        let file = URL(fileURLWithPath: "/folder/map.img")
        XCTAssertThrowsError(try FileTools.naming(file) { throw POSIXError(.EIO) }) { error in
            let error = error as NSError
            XCTAssertEqual(error.userInfo[NSFilePathErrorKey] as? String, file.path)
            XCTAssertEqual(error.code, Int(POSIXErrorCode.EIO.rawValue))
        }
    }
}

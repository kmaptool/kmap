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

    // MARK: Names

    func testARegionIdBecomesAFilesystemSafeToken() {
        // For the name of the map file.
        XCTAssertEqual(FileTools.slugify("continent/large-region"), "continent-large-region")
        XCTAssertEqual(
            FileTools.slugify("continent/large-region/child-region"),
            "continent-large-region-child-region"
        )
        XCTAssertEqual(
            FileTools.slugify("parent-region/child-region"),
            "parent-region-child-region"
        )
        XCTAssertEqual(FileTools.slugify("border-region-district"), "border-region-district")
        XCTAssertEqual(FileTools.slugify("Border-Region"), "border-region")
    }

    func testAFolderIsEmptyOnlyWithNothingInItAtAll() throws {
        let folder = directory.appendingPathComponent("empty", isDirectory: true)
        XCTAssertFalse(FileTools.isEmptyFolder(folder), "absent")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertTrue(FileTools.isEmptyFolder(folder))
        try Data().write(to: folder.appendingPathComponent(".hidden"))
        XCTAssertFalse(FileTools.isEmptyFolder(folder), "a hidden file is a file")
        XCTAssertFalse(FileTools.isEmptyFolder(folder.appendingPathComponent(".hidden")), "a file is no folder")
    }

    func testNothingThatCouldConfuseAPathSurvives() {
        XCTAssertFalse(FileTools.slugify("../../etc/passwd").contains("/"))
        XCTAssertFalse(FileTools.slugify("a b\tc").contains(" "))
        XCTAssertFalse(FileTools.slugify("what?*|<>").contains("?"))
        // So that no file is named "-something".
        XCTAssertEqual(FileTools.slugify("/leading/"), "leading")
        XCTAssertEqual(FileTools.slugify("---"), "")
    }

    // MARK: Asking about files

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

    func testAFolderIsListedThroughALinkToIt() throws {
        _ = try write("a.hgt"); _ = try write(".hidden")
        let link = try scratchFolder().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: directory)
        XCTAssertEqual(FileTools.contents(of: link).map(\.path), [link.appendingPathComponent("a.hgt").path])
        XCTAssertEqual(try FileTools.entries(of: link).map(\.lastPathComponent).sorted(), [".hidden", "a.hgt"])
    }
    #endif

    func testContentsAreSortedAndCanBeFilteredByExtensionWhateverItsCase() throws {
        _ = try write("b.hgt"); _ = try write("a.hgt")
        _ = try write("c.HGT"); _ = try write("notes.txt")
        XCTAssertEqual(
            FileTools.contents(of: directory).map(\.lastPathComponent),
            ["a.hgt", "b.hgt", "c.HGT", "notes.txt"]
        )
        XCTAssertEqual(
            FileTools.contents(of: directory, extension: "hgt")
                .map(\.lastPathComponent),
            ["a.hgt", "b.hgt", "c.HGT"]
        )
        XCTAssertTrue(
            FileTools.contents(of: directory.appendingPathComponent("absent"))
                .isEmpty
        )
    }

    func testRemovingSomethingAbsentIsNotAnError() {
        FileTools.removeIfPresent(directory.appendingPathComponent("absent"))
    }

    func testTheFreeSpaceOfARealVolumeIsAPositiveNumber() throws {
        XCTAssertGreaterThan(try XCTUnwrap(FileTools.freeSpaceBytes(at: directory)), 0)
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

    // MARK: Types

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

    func testAWalkGoesThroughLinkedFoldersAndNamesFilesThroughTheLink() throws {
        // The cache is a link, and so is the folder of 1 source.
        let elsewhere = directory.appendingPathComponent("elsewhere/COP1")
        let disk = directory.appendingPathComponent("disk/fab")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        try FileTools.write(Data(), to: elsewhere.appendingPathComponent("N44E033.hgt"))
        try FileTools.write(Data(), to: elsewhere.appendingPathComponent(".N44E034.hgt"))
        try FileTools.write(Data(), to: disk.appendingPathComponent("N45E033.hgt"))
        let cache = directory.appendingPathComponent("hgt")
        do {
            try FileManager.default.createSymbolicLink(
                at: cache,
                withDestinationURL: directory.appendingPathComponent("elsewhere")
            )
            try FileManager.default.createSymbolicLink(
                at: cache.appendingPathComponent("FAB1"),
                withDestinationURL: disk
            )
            // A link back up, which is not to be followed round.
            try FileManager.default.createSymbolicLink(
                at: disk.appendingPathComponent("up"),
                withDestinationURL: directory
            )
        } catch {
            throw XCTSkip("this machine does not let a test make links: \(error)")
        }
        let found = FileTools.filesThroughLinks(under: cache, extension: "hgt")
        let shown = found.map { $0.pathComponents.suffix(3).joined(separator: "/") }
        XCTAssertEqual(shown, ["hgt/COP1/N44E033.hgt", "hgt/FAB1/N45E033.hgt"])
    }

    #if os(Windows)
    /// URL resource values trap on Windows on a file of 2 to 4 GB, as the map of a large country.
    func testAFileOfSeveralGigabytesIsAnsweredFor() throws {
        let big = try write("big.img")
        try Self.makeSparse(big, size: 2_500_000_000)
        XCTAssertEqual(FileTools.size(of: big), 2_500_000_000)
        XCTAssertEqual(FileTools.type(of: big), .typeRegular)
        XCTAssertNotNil(FileTools.modified(of: big))
        XCTAssertEqual(FileTools.allFiles(under: directory).map(\.lastPathComponent), ["big.img"])
        XCTAssertTrue(FileTools.isRegularFile(big))
        XCTAssertFalse(FileTools.isDirectoryItself(big))
        XCTAssertFalse(TypLibrary.isDirectory(big))
    }

    /// Without writing, so it takes no disk space.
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

    /// Plain, from Foundation, or wrapped.
    func testAFullDiskIsKnownHoweverItIsWrapped() {
        XCTAssertTrue(FileTools.isOutOfSpace(POSIXError(.ENOSPC)))
        XCTAssertTrue(FileTools.isOutOfSpace(CocoaError(.fileWriteOutOfSpace)))
        #if !os(Windows)
        XCTAssertTrue(FileTools.isOutOfSpace(POSIXError(.EDQUOT)), "a quota")
        #endif
        let wrapped = NSError(
            domain: NSCocoaErrorDomain,
            code: CocoaError.fileWriteUnknown.rawValue,
            userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)]
        )
        XCTAssertTrue(FileTools.isOutOfSpace(wrapped))
        XCTAssertFalse(FileTools.isOutOfSpace(POSIXError(.EACCES)))
        XCTAssertFalse(FileTools.isOutOfSpace(CocoaError(.fileWriteNoPermission)))
    }

    // MARK: Tree size

    /// Folders themselves have no size.
    func testATreeWeighsItsFilesOnly() throws {
        let tree = directory.appendingPathComponent("map.gmap")
        try FileManager.default.createDirectory(
            at: tree.appendingPathComponent("a/b"),
            withIntermediateDirectories: true
        )
        try FileTools.write(Data(count: 300), to: tree.appendingPathComponent("a/1.img"))
        try FileTools.write(Data(count: 200), to: tree.appendingPathComponent("a/b/2.img"))
        XCTAssertEqual(FileTools.treeSize(of: tree), 500)
        XCTAssertEqual(FileTools.treeSize(of: tree.appendingPathComponent("a/1.img")), 300, "a file is itself")
    }

    func testAFileWithAnotherNameElsewhereIsNotFreed() throws {
        let kept = try write("cached.osm.pbf", bytes: 700), tree = directory.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: tree, withIntermediateDirectories: true)
        try FileTools.write(Data(count: 50), to: tree.appendingPathComponent("1.img"))
        try XCTSkipUnless(FileTools.hardLink(kept, at: tree.appendingPathComponent("held.osm.pbf")), "no hard links")
        XCTAssertEqual(FileTools.treeSize(of: tree), 750)
        XCTAssertEqual(FileTools.sizeFreed(byRemoving: tree), 50)
        try FileTools.remove(kept)
        XCTAssertEqual(FileTools.sizeFreed(byRemoving: tree), 750, "the only name by now")
    }

    #if !os(Windows)
    /// What it leads to stays where it is.
    func testATreeCountsALinkAsItself() throws {
        let target = try write("big.hgt", bytes: 10_000)
        let tree = directory.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: tree, withIntermediateDirectories: true)
        try FileTools.write(Data(count: 100), to: tree.appendingPathComponent("1.img"))
        let link = tree.appendingPathComponent("cell.hgt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let linkBytes = (try FileManager.default.attributesOfItem(atPath: link.path)[.size] as? NSNumber)?.int64Value
        XCTAssertEqual(FileTools.treeSize(of: tree), 100 + (linkBytes ?? 0))
        XCTAssertLessThan(FileTools.treeSize(of: tree), 10_000)
    }
    #endif

    /// Foundation keeps the first answer in the value of the URL.
    func testAFolderIsLookedAtAnew() throws {
        let place = try scratchFolder().appendingPathComponent("place")
        Paths.ensure(place)
        XCTAssertTrue(FileTools.isDirectoryItself(place))
        try FileTools.remove(place)
        try FileTools.write("a file", to: place)
        XCTAssertFalse(FileTools.isDirectoryItself(place))
    }
}

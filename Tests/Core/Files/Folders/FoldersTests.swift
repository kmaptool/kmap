import XCTest

@testable import kmap

final class FoldersTests: XCTestCase {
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

    func testAFolderIsEmptyOnlyWithNothingInItAtAll() throws {
        let folder = directory.appendingPathComponent("empty", isDirectory: true)
        XCTAssertFalse(Folders.isEmpty(folder), "absent")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertTrue(Folders.isEmpty(folder))
        try Data().write(to: folder.appendingPathComponent(".hidden"))
        XCTAssertFalse(Folders.isEmpty(folder), "a hidden file is a file")
        XCTAssertFalse(Folders.isEmpty(folder.appendingPathComponent(".hidden")), "a file is no folder")
    }

    /// Without the size of the folders themselves.
    func testATreeWeighsItsFilesOnly() throws {
        let tree = directory.appendingPathComponent("map.gmap")
        try FileManager.default.createDirectory(
            at: tree.appendingPathComponent("a/b"),
            withIntermediateDirectories: true
        )
        try FileTools.write(Data(count: 300), to: tree.appendingPathComponent("a/1.img"))
        try FileTools.write(Data(count: 200), to: tree.appendingPathComponent("a/b/2.img"))
        XCTAssertEqual(Folders.size(of: tree), 500)
        XCTAssertEqual(Folders.size(of: tree.appendingPathComponent("a/1.img")), 300, "a file is itself")
    }

    func testAFileWithAnotherNameElsewhereIsNotFreed() throws {
        let kept = try write("cached.osm.pbf", bytes: 700), tree = directory.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: tree, withIntermediateDirectories: true)
        try FileTools.write(Data(count: 50), to: tree.appendingPathComponent("1.img"))
        try XCTSkipUnless(FileTools.hardLink(kept, at: tree.appendingPathComponent("held.osm.pbf")), "no hard links")
        XCTAssertEqual(Folders.size(of: tree), 750)
        XCTAssertEqual(Folders.sizeFreed(byRemoving: tree), 50)
        try FileTools.remove(kept)
        XCTAssertEqual(Folders.sizeFreed(byRemoving: tree), 750, "the only name by now")
    }

    #if !os(Windows)
    /// The target of the link stays.
    func testATreeCountsALinkAsItself() throws {
        let target = try write("big.hgt", bytes: 10_000)
        let tree = directory.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: tree, withIntermediateDirectories: true)
        try FileTools.write(Data(count: 100), to: tree.appendingPathComponent("1.img"))
        let link = tree.appendingPathComponent("cell.hgt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let linkBytes = (try FileManager.default.attributesOfItem(atPath: link.path)[.size] as? NSNumber)?.int64Value
        XCTAssertEqual(Folders.size(of: tree), 100 + (linkBytes ?? 0))
        XCTAssertLessThan(Folders.size(of: tree), 10_000)
    }
    #endif
}

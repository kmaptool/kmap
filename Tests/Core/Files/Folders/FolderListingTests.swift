import XCTest

@testable import kmap

final class FolderListingTests: XCTestCase {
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

    #if !os(Windows)
    func testAFolderIsListedThroughALinkToIt() throws {
        _ = try write("a.hgt"); _ = try write(".hidden")
        let link = try scratchFolder().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: directory)
        XCTAssertEqual(FolderListing.contents(of: link).map(\.path), [link.appendingPathComponent("a.hgt").path])
        XCTAssertEqual(try FolderListing.entries(of: link).map(\.lastPathComponent).sorted(), [".hidden", "a.hgt"])
    }
    #endif

    func testContentsAreSortedAndCanBeFilteredByExtensionWhateverItsCase() throws {
        _ = try write("b.hgt"); _ = try write("a.hgt")
        _ = try write("c.HGT"); _ = try write("notes.txt")
        XCTAssertEqual(
            FolderListing.contents(of: directory).map(\.lastPathComponent),
            ["a.hgt", "b.hgt", "c.HGT", "notes.txt"]
        )
        XCTAssertEqual(
            FolderListing.contents(of: directory, extension: "hgt")
                .map(\.lastPathComponent),
            ["a.hgt", "b.hgt", "c.HGT"]
        )
        XCTAssertTrue(
            FolderListing.contents(of: directory.appendingPathComponent("absent"))
                .isEmpty
        )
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
            // A link to a folder above.
            try FileManager.default.createSymbolicLink(
                at: disk.appendingPathComponent("up"),
                withDestinationURL: directory
            )
        } catch {
            throw XCTSkip("this machine does not let a test make links: \(error)")
        }
        let found = FolderListing.filesThroughLinks(under: cache, extension: "hgt")
        let shown = found.map { $0.pathComponents.suffix(3).joined(separator: "/") }
        XCTAssertEqual(shown, ["hgt/COP1/N44E033.hgt", "hgt/FAB1/N45E033.hgt"])
    }
}

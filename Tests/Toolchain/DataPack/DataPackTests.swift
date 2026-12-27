import XCTest

@testable import kmap

#if !os(Windows)
final class DataPackTests: XCTestCase {
    func testAPackIsInstalledOnlyWhole() throws {
        let folder = try scratchFolder(), real = folder.appendingPathComponent("real.zip")
        let link = folder.appendingPathComponent("sea-latest.zip")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let pack = DataPack(id: .sea, url: DataPack.sea.url, file: link, what: "coastline data", withoutIt: "")
        XCTAssertFalse(pack.isInstalled)
        let whole = ZipFixture.whole(bytes: Int(DataPack.smallestPack) + 1)
        for (bytes, isInstalled) in [
            (whole, true), (whole.dropLast(9), false), (Data(count: whole.count), false),
            (ZipFixture.whole(bytes: Int(DataPack.smallestPack)), false)
        ] {
            try bytes.write(to: real)
            XCTAssertEqual(pack.isInstalled, isInstalled)
        }
    }

    /// An error page may be a sound archive.
    func testASmallArchiveIsNoPack() throws {
        let folder = try scratchFolder()
        try FileTools.write("x", to: folder.appendingPathComponent("a.txt"))
        let archive = folder.appendingPathComponent("a.zip"), process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = folder
        process.arguments = ["-q", archive.path, "a.txt"]
        try XCTSkipUnless(FileTools.exists(process.executableURL!), "no zip")
        try process.run()
        process.waitUntilExit()
        XCTAssertTrue(ZipFile.isWhole(archive))
        XCTAssertFalse(DataPack.isPack(archive))
    }
}
#endif

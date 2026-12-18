import XCTest

@testable import kmap

#if !os(Windows)
final class DataPackTests: XCTestCase {
    func testAPackBehindALinkIsInstalled() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pack-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let real = folder.appendingPathComponent("real.zip")
        _ = FileManager.default.createFile(atPath: real.path, contents: nil)
        let handle = try FileHandle(forWritingTo: real)
        try handle.truncate(atOffset: UInt64(DataPack.smallestPack) + 1)
        try handle.close()
        let link = folder.appendingPathComponent("sea-latest.zip")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let pack = DataPack(id: .sea, url: DataPack.sea.url, file: link, what: "coastline data", withoutIt: "")
        XCTAssertTrue(pack.isInstalled)
    }
}
#endif

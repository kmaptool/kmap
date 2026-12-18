import XCTest

@testable import kmap

final class PinnedDownloadTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-pin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testTheFileWithTheKnownChecksumIsTaken() throws {
        let file = directory.appendingPathComponent("abc.zip")
        try Data("abc".utf8).write(to: file)
        let pinned = PinnedDownload(
            url: URL(string: "https://kmap.invalid/abc.zip")!,
            sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        XCTAssertNoThrow(try pinned.verify(file))
    }

    func testAnyOtherFileIsRefused() throws {
        let file = directory.appendingPathComponent("abc.zip")
        try Data("abd".utf8).write(to: file)
        let pinned = PinnedDownload(
            url: URL(string: "https://kmap.invalid/abc.zip")!,
            sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        XCTAssertThrowsError(try pinned.verify(file))
        XCTAssertThrowsError(try pinned.verify(directory.appendingPathComponent("absent.zip")))
    }
}

import XCTest

@testable import kmap

/// The checksum of a file on disk.
final class FileMD5Tests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-net-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testTheChecksumIsTheOneEveryOtherToolReports() throws {
        // As Geofabrik publishes it: lowercase hex.
        let url = directory.appendingPathComponent("body")
        try FileTools.write(Data("The quick brown fox jumps over the lazy dog".utf8), to: url)
        XCTAssertEqual(try FileMD5.of(url), "9e107d9d372bb6826bd81d3542a419d6")

        let empty = directory.appendingPathComponent("empty")
        try FileTools.write(Data(), to: empty)
        XCTAssertEqual(try FileMD5.of(empty), "d41d8cd98f00b204e9800998ecf8427e")
        // Checked between blocks, so that Ctrl+C does not wait for gigabytes.
        XCTAssertThrowsError(try FileMD5.of(url, shouldStop: { true })) {
            XCTAssertTrue($0 is CancellationError)
        }
    }

    func testAFileLargerThanOneReadIsHashedWhole() throws {
        // More than 1 block of 8 MB.
        let url = directory.appendingPathComponent("big")
        var body = Data(count: 8 * 1024 * 1024)
        body.append(Data("tail".utf8))
        try FileTools.write(body, to: url)
        let whole = try FileMD5.of(url)

        let short = directory.appendingPathComponent("short")
        try FileTools.write(Data(count: 8 * 1024 * 1024), to: short)
        XCTAssertNotEqual(whole, try FileMD5.of(short))
    }

    func testHashingReportsHowFarItHasGot() throws {
        let url = directory.appendingPathComponent("body")
        try FileTools.write(Data(count: 20 * 1024 * 1024), to: url)
        var reported: [Double] = []
        _ = try FileMD5.of(url, progress: { reported.append($0) })
        XCTAssertFalse(reported.isEmpty)
        XCTAssertEqual(reported.last ?? 0, 1, accuracy: 1e-9)
        XCTAssertEqual(reported, reported.sorted(), "the fraction went backwards")
    }

    func testHashingSomethingThatIsNotThereThrowsRatherThanReturningAHash() {
        XCTAssertThrowsError(try FileMD5.of(directory.appendingPathComponent("absent")))
    }
}

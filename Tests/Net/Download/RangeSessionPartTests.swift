import XCTest

@testable import kmap

/// A part and its file.
final class RangeSessionPartTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-net-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testAPartKnowsItsLengthAndReadsItsProgressOffTheDisk() throws {
        // The file is the only record of its progress.
        let url = directory.appendingPathComponent("region.osm.pbf.part2")
        let part = RangeSessionPart(index: 2, start: 100, end: 199, url: url)
        XCTAssertEqual(part.length, 100, "both ends are inside the range")
        XCTAssertEqual(part.written, 0, "no file yet")
        try FileTools.write(Data(count: 40), to: url)
        XCTAssertEqual(part.written, 40)
    }
}

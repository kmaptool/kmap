import XCTest

@testable import kmap

final class BlobFileTests: PBFTestCase {
    private func batch(_ byte: UInt8) -> PackedBlobs { PackedBlobs([.copied(header: [], blob: [byte])]) }

    func testBatchesWaitForTheirTurn() throws {
        let file = try BlobFile(path())
        XCTAssertEqual(file.take(batch(2), ticket: 2), 0)
        XCTAssertEqual(file.take(batch(1), ticket: 1), 0)
        XCTAssertEqual(file.take(batch(0), ticket: 0), 3)
        XCTAssertEqual(file.take(batch(3), ticket: 3), 1)
        file.flush()
        try file.close()
        // Each has a length of 4 bytes in front, 0 here.
        XCTAssertEqual(
            Array(try Data(contentsOf: path())),
            [0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 2, 0, 0, 0, 0, 3]
        )
        XCTAssertNil(file.failure)
    }

    /// As on a full disk.
    func testTheFirstFailedWriteIsKept() throws {
        let file = try BlobFile(path())
        try file.close()
        XCTAssertEqual(file.take(batch(1), ticket: 0), 1)
        XCTAssertNil(file.failure)
        file.flush()
        XCTAssertNotNil(file.failure)
        XCTAssertEqual(file.take(batch(2), ticket: 1), 1, "the batches after it are let go")
        file.flush()
        XCTAssertEqual(try Data(contentsOf: path()).count, 0)
    }
}

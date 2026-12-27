import XCTest

@testable import kmap

final class ContourGridTests: XCTestCase {
    func testRowZeroIsTheNorthEdge() {
        let grid = ContourGrid(samples: [0, 0, 0, 0], n: 2, lat: 44, lon: 33)
        XCTAssertEqual(grid.latitude(0), 45, "the top row of tile N44")
        XCTAssertEqual(grid.latitude(1), 44)
        XCTAssertEqual(grid.longitude(0), 33)
        XCTAssertEqual(grid.longitude(1), 34)
    }

    func testAnEmptyOrOneSampleFileIsRefusedRatherThanTrapping() throws {
        // 0 bytes are a square with a side of 0.
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-contours-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let empty = directory.appendingPathComponent("N44E033.hgt")
        try FileTools.write(Data(), to: empty)
        XCTAssertThrowsError(try ContourGrid(contentsOf: empty))
        let one = directory.appendingPathComponent("N44E034.hgt")
        try FileTools.write(Data([0, 1]), to: one)
        XCTAssertThrowsError(try ContourGrid(contentsOf: one))
    }

    /// The edges have numbers of 32 bits.
    func testAGridTooFineForTheNumbersOfItsEdgesIsRefused() throws {
        XCTAssertTrue(ContourEdges.hold(32768))
        XCTAssertFalse(ContourEdges.hold(32769))
        // Of holes on the disk, and refused before it is read.
        let file = try scratchFolder().appendingPathComponent("N44E033.hgt")
        try FileTools.write(Data(), to: file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 32769 * 32769 * 2)
        try handle.close()
        XCTAssertThrowsError(try ContourGrid(contentsOf: file)) { error in
            guard case ContourTrouble.tooFine = error else { return XCTFail("\(error)") }
        }
    }

    func testAFileNotNamedAfterItsCellIsRefused() throws {
        let folder = try scratchFolder(), bytes = Data(count: 18)
        for (name, isRead) in [("hills.hgt", false), ("N44E033.hgt", true)] {
            let file = folder.appendingPathComponent(name)
            try bytes.write(to: file)
            XCTAssertEqual((try? ContourGrid(contentsOf: file)) != nil, isRead, name)
        }
    }
}

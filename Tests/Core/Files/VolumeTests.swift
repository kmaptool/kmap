import XCTest

@testable import kmap

final class VolumeTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testTheFreeSpaceOfARealVolumeIsAPositiveNumber() throws {
        XCTAssertGreaterThan(try XCTUnwrap(Volume.freeSpace(at: directory)), 0)
    }

    func testAFolderIsOnTheVolumeOfItsFiles() throws {
        let file = directory.appendingPathComponent("a")
        try FileTools.write("text", to: file)
        XCTAssertNotNil(Volume.id(of: directory))
        XCTAssertEqual(Volume.id(of: directory), Volume.id(of: file))
        XCTAssertTrue(Volume.same(directory, file))
        #if !os(Windows)
        XCTAssertFalse(Volume.same(directory, URL(fileURLWithPath: "/dev")))
        XCTAssertFalse(Volume.same(directory, directory.appendingPathComponent("no")), "unknown")
        #endif
    }

    func testTheCaseOfNamesIsThatOfTheVolume() throws {
        try FileTools.write("text", to: directory.appendingPathComponent("a"))
        XCTAssertEqual(
            Volume.foldsCase(in: directory),
            FileTools.exists(directory.appendingPathComponent("A"))
        )
    }
}

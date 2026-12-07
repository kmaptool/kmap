import XCTest

@testable import kmap

#if os(Windows)
import WinSDK
#endif

final class MkgmapFilesTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testBothPassesAreCounted() throws {
        let log = """
            Submitting job 63240001.osm.pbf
            Combining maps
              /work/tiles/ovm_63240001.img
              63240001.osm.pbf -> /work/tiles/63240001.img
              63240002.osm.pbf -> /work/tiles/63240002.img

            """
        try log.write(
            to: directory.appendingPathComponent(MkgmapFiles.name),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(MkgmapFiles.packedCount(in: directory), 3)
    }

    func testNoLogYetIsNothingNamed() {
        XCTAssertEqual(MkgmapFiles.packedCount(in: directory), 0)
    }

    func testTheOverviewNamesTheMapsOnceMore() {
        let files = ["1.img", "2.img", "style.typ"].map { URL(fileURLWithPath: "/tiles/" + $0) }
        XCTAssertEqual(MkgmapFiles.expectedMentions(of: files), 5)
    }

    func testClearingRemovesTheLogAndItsLock() throws {
        let name = MkgmapFiles.name
        for file in [name, name + ".lck"] {
            try "x".write(to: directory.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
        MkgmapFiles.clear(in: directory)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    func testALogHeldOpenByItsWriterIsCounted() throws {
        let url = directory.appendingPathComponent(MkgmapFiles.name)
        try FileTools.write(Data(), to: url)
        let line = Data("  a.img\n".utf8)
        #if os(Windows)
        let handle = url.nativePath.withCString(encodedAs: UTF16.self) {
            CreateFileW(
                $0,
                DWORD(GENERIC_WRITE),
                DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE),
                nil,
                DWORD(OPEN_EXISTING),
                DWORD(FILE_ATTRIBUTE_NORMAL),
                nil
            )
        }
        let held = try XCTUnwrap(handle == INVALID_HANDLE_VALUE ? nil : handle)
        defer { CloseHandle(held) }
        var wrote: DWORD = 0
        XCTAssertTrue(line.withUnsafeBytes { WriteFile(held, $0.baseAddress, DWORD($0.count), &wrote, nil) })
        #else
        let held = try FileHandle(forWritingTo: url)
        defer { try? held.close() }
        held.write(line)
        #endif
        XCTAssertEqual(MkgmapFiles.packedCount(in: directory), 1)
    }
}

import XCTest

@testable import kmap

final class TypDiscoveryTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("typlib-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Only the header is real.
    private func makeTyp(named name: String, family: Int, product: Int = 1) throws -> URL {
        var bytes = [UInt8](repeating: 0, count: 0x60)
        bytes[0] = 0x5B  // header length, low byte
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        bytes[0x2F] = UInt8(family & 0xFF)
        bytes[0x30] = UInt8((family >> 8) & 0xFF)
        bytes[0x31] = UInt8(product & 0xFF)
        bytes[0x32] = UInt8((product >> 8) & 0xFF)
        let url = folder.appendingPathComponent(name)
        try FileTools.write(Data(bytes), to: url)
        return url
    }

    /// Windows lists a folder in reverse, so a skipped one comes first there.
    func testTheScanFindsTheTypsAndSkipsBundlesAndKmapsOwnOutput() throws {
        let garmin = folder.appendingPathComponent("Garmin", isDirectory: true)
        for dir in ["Garmin/maps", "Garmin/old.gmap", "Garmin/built", "Garmin/a/b/c"] {
            Folders.ensure(folder.appendingPathComponent(dir, isDirectory: true))
        }
        _ = try makeTyp(named: "Garmin/maps/topo.typ", family: 1535)
        _ = try makeTyp(named: "Garmin/old.gmap/inside.typ", family: 1536)
        _ = try makeTyp(named: "Garmin/built/ours.typ", family: 1537)
        _ = try makeTyp(named: "Garmin/a/b/kept.typ", family: 1538)
        _ = try makeTyp(named: "Garmin/a/b/c/deep.typ", family: 1539)
        try FileTools.write(Data(), to: garmin.appendingPathComponent("built/build-info.txt"))

        let found = TypDiscovery.discover(in: [garmin], excluding: nil)
        XCTAssertEqual(found.map(\.name), ["kept", "topo"])
        XCTAssertEqual(found.map(\.familyID), [1538, 1535])
    }

    func testATestRunSearchesNoDriveUnlessTold() {
        XCTAssertTrue(TypDiscovery.defaultRoots.isEmpty)
        XCTAssertTrue(TypDiscovery.discover(excluding: nil).isEmpty)
    }

    func testTheRootsAreDirectoriesThatExistAndNothingElse() {
        for root in TypDiscovery.roots() {
            XCTAssertTrue(FileTools.exists(root), root.nativePath)
            XCTAssertEqual(root.lastPathComponent, "Garmin")
        }
    }

    /// It would offer every file for importing into itself.
    func testTheLibraryIsNotOneOfThePlacesSearchedForImports() {
        let roots = TypDiscovery.roots().map(\.standardizedFileURL.path)
        XCTAssertFalse(roots.contains(TypLibrary.directory.standardizedFileURL.path))
    }
}

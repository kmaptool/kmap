import XCTest

@testable import kmap

final class TifCommandTests: XCTestCase {
    private func run(_ arguments: [String]) -> (code: Int32, out: String) {
        var code: Int32 = -1
        let out = CLICapture.of { code = TifCommand(arguments: arguments).run() }.out
        return (code, out)
    }

    #if !os(Windows)
    func testADumpGoesToAPipe() throws {
        let folder = try scratchFolder(), pipe = folder.appendingPathComponent("pipe")
        var fixture = TIFFFixture()
        fixture.samples = (0..<12).map(Float.init)
        let tif = try TIFFFixture.write(fixture, into: folder, as: "a.tif")
        XCTAssertEqual(mkfifo(pipe.path, 0o600), 0)
        // Opened for both, as a reader alone waits for a writer.
        let reader = open(pipe.path, O_RDWR)
        defer { close(reader) }
        XCTAssertEqual(run([tif.path, "--dump", pipe.path]).code, 0)
        var bytes = [UInt8](repeating: 0, count: 100)
        XCTAssertEqual(read(reader, &bytes, 100), 48)
    }

    func testADumpGoesToALinkWithoutAFileAndToAFileInAReadOnlyFolder() throws {
        let folder = try scratchFolder(), link = folder.appendingPathComponent("link")
        var fixture = TIFFFixture()
        fixture.samples = (0..<12).map(Float.init)
        let tif = try TIFFFixture.write(fixture, into: folder, as: "a.tif")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.appendingPathComponent("gone"))
        XCTAssertEqual(run([tif.path, "--dump", link.path]).code, 0)
        XCTAssertEqual(try Data(contentsOf: link).count, 48)
        let closed = folder.appendingPathComponent("closed"), file = closed.appendingPathComponent("o.f32")
        try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
        try FileTools.write(String(repeating: "x", count: 100), to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: closed.path)
        addTeardownBlock {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed.path)
        }
        XCTAssertEqual(run([tif.path, "--dump", file.path]).code, 0)
        XCTAssertEqual(try Data(contentsOf: file).count, 48)
    }
    #endif

    /// The last strip of the damaged one lies past the end of the file.
    func testADumpIsWholeOrNotThere() throws {
        let folder = try scratchFolder(), dump = folder.appendingPathComponent("o.f32")
        var fixture = TIFFFixture()
        fixture.samples = (0..<12).map(Float.init)
        fixture.rowsPerStrip = 1
        let whole = try TIFFFixture.write(fixture, into: folder, as: "whole.tif")
        let made = run([whole.path, "--dump", dump.path])
        XCTAssertEqual(made.code, 0)
        XCTAssertTrue(made.out.hasPrefix("4×3\n"), made.out)
        let samples = try Data(contentsOf: dump)
        XCTAssertEqual(samples.count, 48)
        XCTAssertEqual(Array(samples[4..<8]), withUnsafeBytes(of: Float(1).bitPattern.littleEndian, Array.init))

        let damaged = folder.appendingPathComponent("damaged.tif")
        var bytes = [UInt8](try Data(contentsOf: whole))
        func word(_ at: Int) -> Int { bytes[at..<at + 4].reversed().reduce(0) { $0 << 8 | Int($1) } }
        // The offsets of the 3 strips, 1 row of 8 bytes each.
        let offsets = try XCTUnwrap(
            (8..<bytes.count - 11).first { word($0 + 4) == word($0) + 8 && word($0 + 8) == word($0) + 16 }
        )
        bytes[offsets + 11] = 0x7F
        try Data(bytes).write(to: damaged)
        XCTAssertEqual(run([damaged.path, "--dump", dump.path]).code, CLIExit.failed)
        XCTAssertEqual(try Data(contentsOf: dump), samples, "the earlier one is left")
        XCTAssertEqual(FolderListing.contents(of: folder).count, 3)
    }
}

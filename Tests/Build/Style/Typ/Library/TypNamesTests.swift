import XCTest

@testable import kmap

final class TypNamesTests: XCTestCase {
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

    private func library() -> URL { folder.appendingPathComponent("library", isDirectory: true) }

    func testASecondImportIsDatedRatherThanNumbered() throws {
        let library = self.library()
        let source = try makeTyp(named: "sample_style.typ", family: 3332)
        let day = Date(timeIntervalSince1970: 1_756_000_000)  // 2025-08-24

        let first = try TypImport.take(at: source, into: library, on: day)
        let second = try TypImport.take(at: source, into: library, on: day)

        XCTAssertEqual(first.url.lastPathComponent, "sample_style-3332.txt")
        XCTAssertTrue(
            second.url.lastPathComponent.contains("2025-08-24"),
            "got \(second.url.lastPathComponent)"
        )
        XCTAssertNotEqual(first.url, second.url, "and nothing was written over")
        XCTAssertTrue(FileTools.exists(first.url), "the edited copy is still there")
    }

    func testTwoImportsOnOneDayStillGetSeparateNames() throws {
        let library = self.library()
        let source = try makeTyp(named: "sample_style.typ", family: 3332)
        let day = Date(timeIntervalSince1970: 1_756_000_000)

        let all = try (0..<3).map { _ in try TypImport.take(at: source, into: library, on: day) }
        XCTAssertEqual(Set(all.map(\.url)).count, 3, "a name still has to be free")
        XCTAssertTrue(all[2].url.lastPathComponent.contains("2025-08-24"))
    }

    /// `Foo Bar.typ` is the style `foo-bar`, which a profile may hold.
    func testANameIsTakenByAFileWhoseIdItWouldShare() throws {
        let library = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-lib-\(UUID().uuidString)"
        )
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: library) }
        try FileTools.write("x", to: library.appendingPathComponent("Foo Bar.typ"))
        XCTAssertEqual(TypNames.free("foo-bar", extension: "txt", in: library).lastPathComponent, "foo-bar-2.txt")
        // A profile may hold `foo-bar-2`.
        try FileTools.write("x", to: library.appendingPathComponent("foo-bar.txt"))
        XCTAssertEqual(TypNames.free("foo-bar", extension: "txt", in: library).lastPathComponent, "foo-bar-3.txt")
        XCTAssertEqual(TypNames.free("other", extension: "txt", in: library).lastPathComponent, "other.txt")
    }

    /// They would be 1 style and share 1 original.
    func testANameIsTakenWhicheverTheExtension() throws {
        let library = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-lib-\(UUID().uuidString)"
        )
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: library) }
        try FileTools.write("x", to: library.appendingPathComponent("base.typ"))
        XCTAssertNotEqual(TypNames.free("base", extension: "txt", in: library).lastPathComponent, "base.txt")
        XCTAssertNotEqual(TypNames.dated("base", extension: "txt", in: library).lastPathComponent, "base.txt")
        // A compiled entry is its own original.
        let originals = TypKeptFiles.originalsDirectory(in: library)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try FileTools.write("x", to: originals.appendingPathComponent("base.typ"))
        XCTAssertNil(TypKeptFiles.original(of: library.appendingPathComponent("base.typ"), library: library))
        XCTAssertNotNil(TypKeptFiles.original(of: library.appendingPathComponent("base.txt"), library: library))
    }

    /// A file named only by its extension is hidden.
    func testANameWithoutLettersGetsOne() throws {
        let library = try scratchFolder()
        let first = try TypLibrary.adopt(source: "", named: "!!!", into: library)
        let second = try TypLibrary.adopt(source: "", named: "…", into: library)
        XCTAssertEqual([first, second].map(\.lastPathComponent), ["style.txt", "style-2.txt"])
        XCTAssertEqual(TypLibrary.contents(in: library).count, 2)
    }
}

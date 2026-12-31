import XCTest

@testable import kmap

final class TypLibraryTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("typlib-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func library() -> URL { folder.appendingPathComponent("library", isDirectory: true) }

    func testTheLibraryListsTypsAndSourcesAndNothingElse() throws {
        let library = self.library()
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        for name in ["a.typ", "b.txt", "notes.md", "map.img"] {
            try FileTools.write(Data("x".utf8), to: library.appendingPathComponent(name))
        }
        XCTAssertEqual(
            TypLibrary.contents(in: library).map(\.lastPathComponent),
            ["a.typ", "b.txt"]
        )
    }

    func testAMissingLibraryIsEmptyRatherThanAnError() {
        XCTAssertEqual(TypLibrary.contents(in: folder.appendingPathComponent("nope")), [])
    }

    func testEditedSourceIsWrittenBackOverTheLibraryFile() throws {
        let library = self.library()
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let file = library.appendingPathComponent("mine.txt")
        try FileTools.write(Data("[_id]\nFID=1\n[end]".utf8), to: file)

        try TypLibrary.save("[_id]\nFID=2\n[end]", to: file, library: library)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "[_id]\nFID=2\n[end]")
    }

    func testWritingOutsideTheLibraryIsRefusedAndNothingIsCreated() {
        let stranger = folder.appendingPathComponent("somebody-elses.typ")
        XCTAssertThrowsError(try TypLibrary.save("x", to: stranger, library: library()))
        XCTAssertFalse(FileTools.exists(stranger))
    }

    /// It is made again on every version change.
    func testTheMaterializedStyleDirectoryIsNotSomewhereKmapWrites() {
        XCTAssertFalse(
            TypLibrary.mayWrite(
                to: Paths.styles
                    .appendingPathComponent("something.typ.txt")
            )
        )
        XCTAssertFalse(
            TypLibrary.mayWrite(
                to: StyleFolders.base
                    .appendingPathComponent("points")
            )
        )
    }

    func testALibraryFileIsSomewhereKmapWrites() {
        XCTAssertTrue(
            TypLibrary.mayWrite(
                to: TypLibrary.directory
                    .appendingPathComponent("borrowed.typ")
            )
        )
    }

    func testASubfolderOfTheLibraryIsNotTheLibrary() {
        XCTAssertFalse(
            TypLibrary.mayWrite(
                to: TypKeptFiles.originalsDirectory()
                    .appendingPathComponent("x.typ")
            )
        )
    }

    func testAdoptingWritesAnEditableSourceIntoTheLibrary() throws {
        let landed = try TypLibrary.adopt(
            source: "[_id]\nFID=6324\n[end]",
            named: "Sample Style (mine)",
            into: library()
        )
        XCTAssertEqual(landed.pathExtension, "txt")
        XCTAssertTrue(TypLibrary.mayWrite(to: landed, library: library()))
        XCTAssertEqual(try String(contentsOf: landed, encoding: .utf8), "[_id]\nFID=6324\n[end]")
    }

    func testAdoptingTwiceKeepsBoth() throws {
        let first = try TypLibrary.adopt(source: "a", named: "sample-style", into: library())
        let second = try TypLibrary.adopt(source: "b", named: "sample-style", into: library())
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "a")
    }

    func testANewStyleIsValidAndEmpty() throws {
        let url = try TypLibrary.create(
            named: "From Scratch",
            familyID: 4242,
            into: library()
        )
        let source = try XCTUnwrap(TypSource.read(url))

        XCTAssertEqual(source.familyID, 4242)
        XCTAssertEqual(source.sections.count, 0)
        XCTAssertTrue(TypLibrary.mayWrite(to: url, library: library()))
        XCTAssertEqual(url.pathExtension, "txt")
    }

    /// A polygon added later is drawn only with an entry in it.
    func testANewStyleHasSomewhereToPutADrawOrderEntry() throws {
        let url = try TypLibrary.create(named: "scratch", into: library())
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("[_drawOrder]"), text)
    }

    func testTwoNewStylesWithTheSameNameBothSurvive() throws {
        let first = try TypLibrary.create(named: "mine", into: library())
        let second = try TypLibrary.create(named: "mine", into: library())
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(TypLibrary.contents(in: library()).count, 2)
    }

    func testASaveKeepsWindowsLineEnds() throws {
        let library = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-lib-\(UUID().uuidString)"
        )
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: library) }
        let url = library.appendingPathComponent("windows.txt")
        try Data("[_id]\r\nFID=1\r\n[end]\r\n".utf8).write(to: url)
        try TypLibrary.save("[_id]\nFID=2\n[end]\n", to: url, library: library)
        XCTAssertEqual(String(decoding: try Data(contentsOf: url), as: UTF8.self), "[_id]\r\nFID=2\r\n[end]\r\n")
    }

    /// It would be saved as `?`.
    func testASaveThePageCannotHoldIsRefusedAndTheFileKept() throws {
        let library = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-lib-\(UUID().uuidString)"
        )
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: library) }
        let url = library.appendingPathComponent("baltic.txt")
        let bytes: [UInt8] = Array("[_id]\nCodePage=1257\n[end]\nString=0x04,".utf8) + [0xE0, 0x0A]
        try Data(bytes).write(to: url)
        let text = TypText(decoding: bytes).text + "String=0x19,\u{41B}\n"
        XCTAssertThrowsError(try TypLibrary.save(text, to: url, library: library)) {
            XCTAssertTrue($0.localizedDescription.contains("\u{41B}"), $0.localizedDescription)
        }
        XCTAssertEqual([UInt8](try Data(contentsOf: url)), bytes)
    }

    /// Another program may change the file after a screen has read it.
    func testAnEditIsMadeInTheFileAsItIsNow() throws {
        let library = self.library()
        let url = try TypLibrary.create(named: "mine", familyID: 7, into: library)
        try FileTools.write("[_id]\r\nFID=8\r\n[end]\r\n; mine\r\n", to: url)
        try TypLibrary.edit(url, library: library) {
            XCTAssertEqual($0.familyID, 8)
            return $0.text + "; more\n"
        }
        XCTAssertEqual(
            try String(contentsOf: url, encoding: .utf8),
            "[_id]\r\nFID=8\r\n[end]\r\n; mine\r\n; more\r\n"
        )
        try FileTools.remove(url)
        XCTAssertThrowsError(try TypLibrary.edit(url, library: library) { $0.text })
        XCTAssertFalse(FileTools.exists(url))
    }

    /// By several kmaps.
    func testChangesAtOnceAreAllKept() throws {
        let library = library(), file = library.appendingPathComponent("mine.txt")
        Folders.ensure(library)
        try FileTools.write("[_id]\nFID=1\n[end]\n", to: file)
        DispatchQueue.concurrentPerform(iterations: 12) { number in
            do {
                try TypLibrary.edit(file, library: library) { $0.text + "; \(number).\n" }
                _ = try TypLibrary.create(named: "new", into: library)
                _ = try TypLibrary.adopt(source: "[_id]\nFID=2\n[end]", named: "copy", from: file, into: library)
            } catch { XCTFail("\(error)") }
        }
        let text = try String(contentsOf: file, encoding: .utf8)
        for number in 0..<12 { XCTAssertTrue(text.contains("; \(number).\n"), "\(number)") }
        XCTAssertEqual(TypLibrary.contents(in: library).count, 1 + 12 + 12)
    }

    #if canImport(Darwin)
    /// Foundation drops `/private` only from the path of a file that exists.
    func testAMissingFileIsInTheLibraryByAnyOfItsPaths() {
        let long = URL(fileURLWithPath: "/private" + folder.path), missing = long.appendingPathComponent("no.txt")
        XCTAssertTrue(TypLibrary.mayWrite(to: missing, library: folder))
        XCTAssertTrue(TypLibrary.mayWrite(to: folder.appendingPathComponent("no.txt"), library: long))
    }
    #endif
}

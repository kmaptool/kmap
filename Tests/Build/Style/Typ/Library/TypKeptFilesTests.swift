import XCTest

@testable import kmap

final class TypKeptFilesTests: XCTestCase {
    private static let source = "[_id]\nFID=6324\nProductCode=1\nCodePage=1252\n[end]\n"

    private var folder: URL!
    private var library: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-\(UUID().uuidString)")
        library = folder.appendingPathComponent("typ")
        Folders.ensure(library)
        addTeardownBlock { [folder] in if let folder { FileTools.removeIfPresent(folder) } }
    }

    /// Files of a style deleted by hand, whose name is free again.
    private func leave(_ stem: String) throws {
        for place in [originals(stem), sheets(stem)] {
            Folders.ensure(place.deletingLastPathComponent())
            try FileTools.write("of another style", to: place)
        }
    }

    private func originals(_ stem: String) -> URL {
        TypKeptFiles.originalsDirectory(in: library).appendingPathComponent(stem + ".typ")
    }

    private func sheets(_ stem: String) -> URL {
        TypKeptFiles.sheetsDirectory(in: library).appendingPathComponent(stem + ".txt")
    }

    private func outside(_ name: String, _ data: Data) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileTools.write(data, to: url)
        return url
    }

    private var compiled: Data {
        var bytes = [UInt8](repeating: 0, count: 0x60)
        bytes[0] = 0x5B
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        bytes[0x2F] = 0x2A
        bytes[0x31] = 0x01
        return Data(bytes)
    }

    private func assertHasNothing(_ url: URL, line: UInt = #line) {
        XCTAssertNil(TypKeptFiles.original(of: url, library: library), line: line)
        XCTAssertNil(TypKeptFiles.sheet(of: url, library: library), line: line)
    }

    func testANewStyleGetsNoFilesOfADeletedOne() throws {
        try leave("made")
        assertHasNothing(try TypLibrary.create(named: "made", into: library))
        try leave("adopted")
        assertHasNothing(try TypLibrary.adopt(source: Self.source, named: "adopted", into: library))
        try leave("taken-6324")
        let source = try outside("taken.txt", Data(Self.source.utf8))
        assertHasNothing(try TypImport.take(at: source, into: library).url)
    }

    func testARenamedStyleAndACopyGetNoFilesOfADeletedOne() throws {
        let style = try TypLibrary.create(named: "mine", into: library)
        try leave("new")
        assertHasNothing(try TypEntry.rename(style, to: "new", library: library))

        let day = Date(timeIntervalSince1970: 1_767_000_000)
        let copy = TypNames.dated("new", extension: "txt", in: library, on: day)
        try leave(copy.deletingPathExtension().lastPathComponent)
        let new = library.appendingPathComponent("new.txt")
        XCTAssertEqual(try TypEntry.duplicate(new, library: library, on: day), copy)
        assertHasNothing(copy)
    }

    func testACompiledImportKeepsOnlyItsOwnOriginal() throws {
        try leave("map-42")
        let file = try outside("map.typ", compiled), style = try TypImport.take(at: file, into: library).url
        XCTAssertEqual(style.lastPathComponent, "map-42.txt")
        XCTAssertEqual(try Data(contentsOf: originals("map-42")), compiled)
        XCTAssertNil(TypKeptFiles.sheet(of: style, library: library))
    }

    /// The style was deleted by hand, and its original is imported again.
    func testAnOriginalIsImportedFromItsOwnPlace() throws {
        let file = try outside("map-42.typ", compiled), style = try TypImport.take(at: file, into: library).url
        try FileTools.remove(style)
        XCTAssertEqual(try TypImport.take(at: originals("map-42"), into: library).url, style)
        XCTAssertEqual(try Data(contentsOf: originals("map-42")), compiled)
    }

    func testADeletedStyleTakesItsFilesEvenIfItIsGone() throws {
        let style = try TypLibrary.create(named: "gone", into: library)
        try leave("gone")
        try FileTools.remove(style)
        try TypEntry.delete(style, library: library)
        XCTAssertFalse(FileTools.exists(originals("gone")))
        XCTAssertFalse(FileTools.exists(sheets("gone")))
    }

    /// `a.typ` and `a.txt` together are only made by hand.
    func testACompiledEntryLeavesTheOriginalOfItsNamesake() throws {
        let style = library.appendingPathComponent("a.txt"), other = library.appendingPathComponent("a.typ")
        try FileTools.write(Self.source, to: style)
        try FileTools.write(compiled, to: other)
        Folders.ensure(originals("a").deletingLastPathComponent())
        try FileTools.write(compiled, to: originals("a"))
        try TypEntry.delete(other, library: library)
        XCTAssertNotNil(TypKeptFiles.original(of: style, library: library))
    }
}

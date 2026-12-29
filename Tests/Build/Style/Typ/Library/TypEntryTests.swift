import XCTest

@testable import kmap

final class TypEntryTests: XCTestCase {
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

    func testDeletingTakesTheFileAndTheOriginalKeptBesideIt() throws {
        let result = try TypImport.take(
            at: try makeTyp(named: "borrowed.typ", family: 1535),
            into: library()
        )
        let original = try XCTUnwrap(result.original)
        XCTAssertTrue(FileTools.exists(original))

        try TypEntry.delete(result.url, library: library())

        XCTAssertFalse(FileTools.exists(result.url))
        XCTAssertFalse(
            FileTools.exists(original),
            "the kept binary serves only that file and is orphaned without it"
        )
        XCTAssertEqual(TypLibrary.contents(in: library()), [])
    }

    func testDeletingSomethingOutsideTheLibraryIsRefused() throws {
        let stranger = try makeTyp(named: "theirs.typ", family: 1)
        XCTAssertThrowsError(try TypEntry.delete(stranger, library: library()))
        XCTAssertTrue(FileTools.exists(stranger))
    }

    func testRenamingKeepsTheContentsAndTheExtension() throws {
        let landed = try TypImport.take(
            at: try makeTyp(named: "borrowed.typ", family: 1535),
            into: library()
        ).url
        let before = try String(contentsOf: landed, encoding: .utf8)

        let moved = try TypEntry.rename(landed, to: "My Winter Look", library: library())

        XCTAssertEqual(moved.pathExtension, landed.pathExtension)
        XCTAssertTrue(moved.lastPathComponent.contains("winter"), moved.lastPathComponent)
        XCTAssertEqual(try String(contentsOf: moved, encoding: .utf8), before)
        XCTAssertFalse(FileTools.exists(landed))
    }

    func testRenamingBringsTheKeptOriginalWithIt() throws {
        let result = try TypImport.take(
            at: try makeTyp(named: "borrowed.typ", family: 1535),
            into: library()
        )
        let moved = try TypEntry.rename(result.url, to: "renamed", library: library())
        let expected = TypKeptFiles.originalsDirectory(in: library())
            .appendingPathComponent(moved.deletingPathExtension().lastPathComponent + ".typ")
        XCTAssertTrue(FileTools.exists(expected))
        XCTAssertFalse(FileTools.exists(try XCTUnwrap(result.original)))
    }

    func testRenamingOntoATakenNameDoesNotOverwriteIt() throws {
        let first = try TypLibrary.create(named: "alpha", into: library())
        let second = try TypLibrary.create(named: "beta", into: library())
        let moved = try TypEntry.rename(second, to: "alpha", library: library())
        XCTAssertNotEqual(moved, first)
        XCTAssertTrue(FileTools.exists(first))
        XCTAssertEqual(TypLibrary.contents(in: library()).count, 2)
    }

    func testRenamingToItsOwnNameKeepsIt() throws {
        let url = try TypLibrary.create(named: "alpha", into: library())
        XCTAssertEqual(try TypEntry.rename(url, to: "alpha", library: library()), url)
        XCTAssertEqual(try TypEntry.rename(url, to: "Alpha", library: library()), url)
        XCTAssertEqual(TypLibrary.contents(in: library()).count, 1)
    }

    func testRenamingToNothingIsRefused() throws {
        let url = try TypLibrary.create(named: "alpha", into: library())
        XCTAssertThrowsError(try TypEntry.rename(url, to: "   ", library: library()))
        XCTAssertTrue(FileTools.exists(url))
    }

    func testADuplicateIsADatedCopyWithItsOriginalBeside() throws {
        let library = self.library()
        let source = try makeTyp(named: "sample.typ", family: 3332)
        let taken = try TypImport.take(at: source, into: library)
        try FileTools.write("edited by hand", to: taken.url)

        let day = Date(timeIntervalSince1970: 1_756_000_000)  // 2025-08-24
        let copy = try TypEntry.duplicate(taken.url, library: library, on: day)

        XCTAssertNotEqual(copy, taken.url)
        XCTAssertTrue(copy.lastPathComponent.contains("2025-08-24"), copy.lastPathComponent)
        XCTAssertEqual(
            try String(contentsOf: copy, encoding: .utf8),
            "edited by hand",
            "a copy is of what is there, edits and all"
        )
        XCTAssertNotNil(TypKeptFiles.original(of: copy, library: library))
    }

    func testRestoringRewritesTheEntryFromTheBinaryKeptAtImport() throws {
        let library = self.library()
        let source = try makeTyp(named: "sample.typ", family: 3332)
        let taken = try TypImport.take(at: source, into: library)
        let asImported = try String(contentsOf: taken.url, encoding: .utf8)

        try FileTools.write("ruined", to: taken.url)
        try TypEntry.restore(taken.url, library: library)

        // The header names the file it was decompiled from.
        func body(_ text: String) -> [String] {
            Array(
                text.split(separator: "\n", omittingEmptySubsequences: false)
                    .drop { $0.hasPrefix(";") || $0.isEmpty }
                    .map(String.init)
            )
        }
        XCTAssertEqual(
            body(try String(contentsOf: taken.url, encoding: .utf8)),
            body(asImported)
        )
        XCTAssertNotNil(
            TypKeptFiles.original(of: taken.url, library: library),
            "the kept original survives, so this can be done again"
        )
    }

    func testRestoringSaysSoWhenThereIsNothingToGoBackTo() throws {
        let library = self.library()
        let made = try TypLibrary.create(named: "from scratch", into: library)
        XCTAssertNil(TypKeptFiles.original(of: made, library: library))
        XCTAssertThrowsError(try TypEntry.restore(made, library: library))
    }

    func testNeitherWillTouchAFileOutsideTheLibrary() throws {
        let outside = try makeTyp(named: "somebody-elses.typ", family: 1)
        XCTAssertThrowsError(try TypEntry.duplicate(outside, library: library()))
        XCTAssertThrowsError(try TypEntry.restore(outside, library: library()))
        XCTAssertTrue(FileTools.exists(outside), "and it is still there")
    }

    /// `Foo Bar.txt` has the id `foo-bar`, which is free for the file itself.
    func testAFileMayBeRenamedToItsOwnID() throws {
        let library = self.library()
        Folders.ensure(library)
        let url = library.appendingPathComponent("Foo Bar.txt")
        try FileTools.write("[_id]\nFID=1\n[end]\n", to: url)
        XCTAssertEqual(try TypEntry.rename(url, to: "foo bar", library: library).lastPathComponent, "foo-bar.txt")
    }

    func testAStaleOriginalIsNotTakenForThatOfARenamedStyle() throws {
        let library = self.library()
        let style = try TypImport.take(at: try makeTyp(named: "borrowed.typ", family: 1535), into: library).url
        let kept = try Data(contentsOf: try XCTUnwrap(TypKeptFiles.original(of: style, library: library)))
        let stale = TypKeptFiles.originalsDirectory(in: library).appendingPathComponent("new.typ")
        try FileTools.write(Data("stale".utf8), to: stale)
        let renamed = try TypEntry.rename(style, to: "new", library: library)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(TypKeptFiles.original(of: renamed, library: library))), kept)
    }
}

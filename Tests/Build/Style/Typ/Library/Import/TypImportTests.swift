import XCTest

@testable import kmap

final class TypImportTests: XCTestCase {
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

    func testACompiledTypIsDecompiledOnTheWayIn() throws {
        let source = try makeTyp(named: "borrowed.typ", family: 1535)
        let before = try Data(contentsOf: source)

        let result = try TypImport.take(at: source, into: library())

        XCTAssertTrue(result.decompiled)
        XCTAssertEqual(result.url.pathExtension, "txt")
        XCTAssertEqual(
            result.url.deletingLastPathComponent().standardizedFileURL,
            library().standardizedFileURL
        )
        XCTAssertEqual(TypSource.read(result.url)?.familyID, 1535)
        XCTAssertEqual(try Data(contentsOf: source), before, "the original must be untouched")
        let log = try String(contentsOf: TypImportLog.file(in: library()), encoding: .utf8)
        XCTAssertTrue(log.contains("\t\(result.url.lastPathComponent)\t"), log)
        XCTAssertTrue(log.contains("\t\(source.path)\trights confirmed by the user\n"), log)
    }

    /// The source is a reconstruction.
    func testTheOriginalBinaryIsKeptButNotListedAsASecondStyle() throws {
        let result = try TypImport.take(
            at: try makeTyp(named: "borrowed.typ", family: 1535),
            into: library()
        )
        let kept = try XCTUnwrap(result.original)
        XCTAssertTrue(FileTools.exists(kept))
        XCTAssertEqual(kept.pathExtension, "typ")

        XCTAssertEqual(
            TypLibrary.contents(in: library()).map(\.lastPathComponent),
            [result.url.lastPathComponent]
        )
    }

    /// To get back a style whose source was deleted by hand.
    func testAnOriginalIsImportedFromItsOwnPlace() throws {
        let source = try makeTyp(named: "borrowed-1535.typ", family: 1535)
        let first = try TypImport.take(at: source, into: library())
        let kept = try XCTUnwrap(first.original)
        try FileTools.remove(first.url)
        let again = try TypImport.take(at: kept, into: library())
        XCTAssertEqual(again.original, kept)
        XCTAssertEqual(try Data(contentsOf: kept), try Data(contentsOf: source))
        XCTAssertEqual(again.fingerprint, first.fingerprint)
    }

    /// As TYPViewer saves one.
    func testATypSourceInACodePageComesInAsUTF8() throws {
        var bytes = Array("[_id]\nFID=6324\nCodePage=1251\n[end]\n[_point]\nType=0x2f00\nString=0x04,".utf8)
        bytes += CodePageEncoder.encode("Родник", codePage: 1251) ?? []
        bytes += Array("\n[end]\n".utf8)
        let file = folder.appendingPathComponent("theirs.txt")
        try FileTools.write(Data(bytes), to: file)
        let result = try TypImport.take(at: file, into: library())
        let text = try String(contentsOf: result.url, encoding: .utf8)
        XCTAssertTrue(text.hasPrefix(TypEncoder.codingLine))
        XCTAssertTrue(text.contains("Родник"))
    }

    func testATypSourceIsCopiedAsItIs() throws {
        let text = "; a hand-written TYP\n[_id]\nFID=6324\nProductCode=1\nCodePage=1252\n[end]\n"
        let file = folder.appendingPathComponent("mine.txt")
        try FileTools.write(Data(text.utf8), to: file)

        let result = try TypImport.take(at: file, into: library())
        XCTAssertFalse(result.decompiled)
        XCTAssertNil(result.original)
        XCTAssertEqual(
            try String(contentsOf: result.url, encoding: .utf8),
            text,
            "including the comment, which is the whole reason source is source"
        )
    }

    func testTheFamilyIdIsPutInTheNameSoTwoBorrowedLooksAreTellableApart() throws {
        let landed = try TypImport.take(
            at: try makeTyp(named: "style.typ", family: 1535),
            into: library()
        ).url
        XCTAssertTrue(landed.lastPathComponent.contains("1535"), landed.lastPathComponent)
    }

    func testANameThatAlreadyCarriesItsFamilyIdIsNotGivenASecondOne() throws {
        let landed = try TypImport.take(
            at: try makeTyp(named: "style-1535.typ", family: 1535),
            into: library()
        ).url
        XCTAssertEqual(landed.lastPathComponent, "style-1535.txt")
    }

    /// The first may have been edited.
    func testImportingTwiceKeepsBothRatherThanOverwritingTheFirst() throws {
        let source = try makeTyp(named: "borrowed.typ", family: 1535)
        let first = try TypImport.take(at: source, into: library()).url

        try FileTools.write(Data("edited by hand".utf8), to: first)

        let second = try TypImport.take(at: source, into: library()).url

        XCTAssertNotEqual(first, second)
        XCTAssertEqual(
            try String(contentsOf: first, encoding: .utf8),
            "edited by hand",
            "the edited copy must survive a re-import of its original"
        )
        XCTAssertEqual(TypLibrary.contents(in: library()).count, 2)
    }

    func testAFileThatIsNeitherTypNorImgIsRefused() throws {
        let rubbish = folder.appendingPathComponent("notes.md")
        try FileTools.write(Data("hello".utf8), to: rubbish)
        XCTAssertThrowsError(try TypImport.take(at: rubbish, into: library())) { error in
            XCTAssertTrue(
                "\(error)".contains("notATyp") || error.localizedDescription.contains("neither"),
                "\(error)"
            )
        }
    }

    func testAPathThatIsNotThereSaysSoRatherThanFailingSilently() {
        let missing = folder.appendingPathComponent("ghost.typ")
        XCTAssertThrowsError(try TypImport.take(at: missing, into: library()))
        XCTAssertEqual(TypLibrary.contents(in: library()), [])
    }

    func testTheKeptOriginalFollowsTheDatedName() throws {
        let library = self.library()
        let source = try makeTyp(named: "sample_style.typ", family: 3332)
        let day = Date(timeIntervalSince1970: 1_756_000_000)

        _ = try TypImport.take(at: source, into: library, on: day)
        let second = try TypImport.take(at: source, into: library, on: day)

        // A held file is found by that name.
        guard let original = second.original else {
            return XCTFail("a compiled import keeps its original")
        }
        XCTAssertEqual(
            original.deletingPathExtension().lastPathComponent,
            second.url.deletingPathExtension().lastPathComponent
        )
    }

    func testAnImportReportsTheFingerprintOfWhatItTook() throws {
        let library = self.library()
        let source = try makeTyp(named: "product.typ", family: 1550)
        let taken = try TypImport.take(at: source, into: library)
        XCTAssertEqual(taken.fingerprint, TypFingerprint.of(source))
        XCTAssertNotEqual(taken.fingerprint, 0)
    }

    func testAnImportThroughALinkIsAFile() throws {
        let source = folder.appendingPathComponent("source.txt")
        try FileTools.write("[_id]\nFID=7\n[end]\n", to: source)
        let compiled = try makeTyp(named: "borrowed.typ", family: 1535)
        for file in [source, compiled] {
            let link = folder.appendingPathComponent("link." + file.pathExtension)
            do {
                try FileManager.default.createSymbolicLink(
                    atPath: link.path,
                    withDestinationPath: file.lastPathComponent
                )
            } catch {
                throw XCTSkip("no right to make a link")
            }
            let taken = try TypImport.take(at: link, into: library())
            for copy in [taken.url, taken.original].compactMap({ $0 }) {
                let type = try FileManager.default.attributesOfItem(atPath: copy.path)[.type] as? FileAttributeType
                XCTAssertEqual(type, .typeRegular, copy.lastPathComponent)
            }
        }
    }

    /// By 2 kmaps, or 2 times by 1.
    func testImportsAtOnceTakeDifferentNames() throws {
        let source = try makeTyp(named: "borrowed.typ", family: 1535), library = library()
        let taken = Locked<Set<String>>([])
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            guard let made = try? TypImport.take(at: source, into: library) else { return }
            taken.withLock { _ = $0.insert(made.url.lastPathComponent) }
        }
        let names = taken.withLock { $0 }
        XCTAssertEqual(names.count, 8)
        XCTAssertEqual(Set(TypLibrary.contents(in: library).map(\.lastPathComponent)), names)
        let log = try String(contentsOf: TypImportLog.file(in: library), encoding: .utf8)
        for name in names { XCTAssertTrue(log.contains("\t\(name)\t"), name) }
    }

    #if canImport(Darwin)
    /// The flag that Finder calls Locked.
    func testALockedFileIsNotLockedInTheLibrary() throws {
        let text = folder.appendingPathComponent("mine.txt")
        try FileTools.write("[_id]\nFID=6324\nProductCode=1\n[end]\n", to: text)
        for source in [text, try makeTyp(named: "borrowed.typ", family: 1535)] {
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: source.path)
            defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: source.path) }
            let taken = try TypImport.take(at: source, into: library())
            // As kept by an older kmap.
            if let kept = TypKeptFiles.original(of: taken.url, library: library()) {
                try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: kept.path)
            }
            let moved = try TypEntry.rename(taken.url, to: "renamed", library: library())
            let original = TypKeptFiles.original(of: moved, library: library())
            XCTAssertEqual(original != nil, taken.decompiled)
            if let original {
                try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: original.path)
            }
            try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: moved.path)
            let copy = try TypEntry.duplicate(moved, library: library())
            try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: moved.path)
            try TypEntry.delete(copy, library: library())
            XCTAssertFalse(FileTools.exists(copy))
            try TypEntry.delete(moved, library: library())
            XCTAssertEqual(original.map(FileTools.exists), taken.decompiled ? false : nil)
        }
    }
    #endif

    /// The original of a deleted namesake.
    func testACopyThatIsNotDecodedHasNoOriginalOfAnother() throws {
        var bytes = [UInt8](repeating: 0xFF, count: 0x100)
        bytes[0] = 0x5B
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        let file = folder.appendingPathComponent("broken-65535.typ")
        try FileTools.write(Data(bytes), to: file)
        let left = TypKeptFiles.originalsDirectory(in: library()).appendingPathComponent("broken-65535.typ")
        Folders.ensure(left.deletingLastPathComponent())
        try FileTools.write("x", to: left)
        XCTAssertThrowsError(try TypImport.take(at: file, into: library()))
        XCTAssertEqual(TypLibrary.contents(in: library()).map(\.lastPathComponent), ["broken-65535.typ"])
        XCTAssertFalse(FileTools.exists(left))
    }

    /// A file named only by its extension is hidden, and a dash is no name.
    func testANameWithoutLettersGetsOne() throws {
        let taken = try TypImport.take(at: try makeTyp(named: "!!!.typ", family: 1535), into: library())
        XCTAssertEqual(taken.url.lastPathComponent, "style-1535.txt")
    }
}

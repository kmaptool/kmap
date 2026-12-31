import XCTest

@testable import kmap

final class TypImportLogTests: XCTestCase {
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

    /// `isImg` reads `DSKIMG` at 0x10 and nothing else.
    private func makeImg(named name: String) throws -> URL {
        var bytes = [UInt8](repeating: 0, count: 0x40)
        for (i, b) in Array("DSKIMG".utf8).enumerated() { bytes[0x10 + i] = b }
        let url = folder.appendingPathComponent(name)
        try FileTools.write(Data(bytes), to: url)
        return url
    }

    func testAnImportIsWrittenDownWithWhereItCameFrom() throws {
        let library = self.library()
        let source = folder.appendingPathComponent("borrowed.typ")
        let landed = library.appendingPathComponent("borrowed-1550.txt")

        TypImportLog.record(
            from: source,
            to: landed,
            at: Date(timeIntervalSince1970: 1_700_000_000),
            fingerprint: 0xDEAD_BEEF_0000_0001,
            note: "rights confirmed by the user",
            in: library
        )
        TypImportLog.record(
            from: source,
            to: landed,
            at: Date(timeIntervalSince1970: 1_700_003_600),
            note: "rights confirmed by the user",
            in: library
        )

        let log = try String(contentsOf: TypImportLog.file(in: library), encoding: .utf8)
        let lines = log.split(separator: "\n")
        XCTAssertEqual(lines.count, 2, "each import adds a line rather than replacing one")
        XCTAssertTrue(lines[0].contains(source.path), "where it came from")
        XCTAssertTrue(lines[0].contains("borrowed-1550.txt"), "and what it became")
        XCTAssertTrue(lines[0].contains("rights confirmed"))
        XCTAssertTrue(lines[0].contains("2023-11-14"), "and when it was agreed to")
        XCTAssertTrue(
            lines[0].contains("deadbeef00000001"),
            "and which file it was, once the drive that path names is gone"
        )
    }

    func testTheLogIsNotAStyle() {
        // The folder of the log is listed as styles.
        XCTAssertFalse(
            ["typ", "txt"].contains(
                TypImportLog.file().pathExtension.lowercased()
            )
        )
    }

    func testTheMapAStyleWasTakenFromIsReadBackFromTheLog() throws {
        let img = try makeImg(named: "source-map.img")
        let entry = folder.appendingPathComponent("source-map-1520.txt")
        TypImportLog.record(
            from: img,
            to: entry,
            fingerprint: 0xabc,
            note: "rights confirmed",
            in: folder
        )
        XCTAssertEqual(TypImportLog.source(of: entry, library: folder), img)
    }

    func testTheOlderLogShapeWithoutAFingerprintStillAnswers() throws {
        let img = try makeImg(named: "old.img")
        let entry = folder.appendingPathComponent("old-style.txt")
        try FileTools.write(
            "2026-08-24T13:07:20Z\told-style.txt\t\(img.path)\trights confirmed by the user\n",
            to: TypImportLog.file(in: folder)
        )
        XCTAssertEqual(TypImportLog.source(of: entry, library: folder), img)
    }

    func testAMapThatIsGoneOrNotAMapOffersNothing() throws {
        let entry = folder.appendingPathComponent("gone.txt")
        let unplugged = folder.appendingPathComponent("unplugged.img")
        TypImportLog.record(from: unplugged, to: entry, note: "rights", in: folder)
        XCTAssertNil(
            TypImportLog.source(of: entry, library: folder),
            "the drive it named is not there"
        )

        let lone = try makeTyp(named: "lone.typ", family: 1)
        let loneEntry = folder.appendingPathComponent("lone-1.txt")
        TypImportLog.record(from: lone, to: loneEntry, note: "rights", in: folder)
        XCTAssertNil(TypImportLog.source(of: loneEntry, library: folder))
    }

    /// A later style of the name would be recovered from another's map.
    func testTheMapFollowsARenameAndGoesWithADelete() throws {
        let img = try makeImg(named: "taken.img")
        let entry = try TypLibrary.create(named: "taken", into: folder)
        TypImportLog.record(from: img, to: entry, note: "rights", in: folder)

        let moved = try TypEntry.rename(entry, to: "kept", library: folder)
        XCTAssertEqual(TypImportLog.source(of: moved, library: folder), img)
        let again = try TypLibrary.create(named: "taken", into: folder)
        XCTAssertEqual(again.lastPathComponent, entry.lastPathComponent)
        XCTAssertNil(TypImportLog.source(of: again, library: folder))

        try TypEntry.delete(moved, library: folder)
        _ = try TypLibrary.create(named: "kept", into: folder)
        XCTAssertNil(TypImportLog.source(of: moved, library: folder))
    }

    func testTheLatestImportOfAnEntryWins() throws {
        let first = try makeImg(named: "first.img")
        let second = try makeImg(named: "second.img")
        let entry = folder.appendingPathComponent("twice.txt")
        TypImportLog.record(from: first, to: entry, note: "rights", in: folder)
        TypImportLog.record(from: second, to: entry, note: "rights", in: folder)
        XCTAssertEqual(TypImportLog.source(of: entry, library: folder), second)
    }

    func testALogThatCannotBeReadIsNotOverwritten() throws {
        Folders.ensure(library())
        let log = TypImportLog.file(in: library())
        try FileTools.write(Data([0x61, 0xFF, 0x0A]), to: log)
        try TypImport.take(at: try makeTyp(named: "borrowed.typ", family: 1535), into: library())
        XCTAssertEqual(try Data(contentsOf: log), Data([0x61, 0xFF, 0x0A]))
    }

    /// Deleted by hand, so the log still has its map.
    func testANewStyleHasNotTheMapOfItsNamesake() throws {
        let img = try makeImg(named: "taken.img")
        let gone = try TypLibrary.create(named: "gone", into: folder)
        for make in [
            { try TypLibrary.create(named: "gone", into: self.folder) },
            { try TypLibrary.adopt(source: "", named: "gone", into: self.folder) },
            {
                try TypEntry.rename(
                    TypLibrary.create(named: "other", into: self.folder),
                    to: "gone",
                    library: self.folder
                )
            }
        ] {
            TypImportLog.record(from: img, to: gone, note: "rights", in: folder)
            try FileTools.remove(gone)
            XCTAssertEqual(try make().lastPathComponent, gone.lastPathComponent)
            XCTAssertNil(TypImportLog.source(of: gone, library: folder))
        }
    }
}

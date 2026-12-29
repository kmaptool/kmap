import XCTest

@testable import kmap

/// The sections of the marks go with the build, only where missing, and never into the imported
/// file.
final class TypAugmentTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("augment-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: self.folder) }
    }

    private func write(_ text: String, as name: String = "style.txt") throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileTools.write(text, to: url)
        return url
    }

    /// The usual order: the tints over all vegetation.
    private static let settled = """
        [_id]
        FID=1
        ProductCode=1
        CodePage=1252
        [end]

        [_drawOrder]
        Type=0x027,1
        Type=0x059,2
        Type=0x04e,3
        Type=0x050,3
        Type=0x055,3
        Type=0x003,4
        Type=0x010,4
        Type=0x01a,4
        Type=0x013,5
        [end]

        [_polygon]
        Type=0x10
        Xpm="0 0 2 0"
        "1 c #E9E5DD"
        "2 c #404040"
        String=0x00,Residential
        [end]

        [_polygon]
        Type=0x59
        Xpm="0 0 2 0"
        "1 c #B8DCA0"
        "2 c #1E401E"
        String=0x00,Woodland
        [end]
        """

    private func levels(in text: String) -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: TypSource.parse(text).drawOrder.map { ($0.code, $0.level) })
    }

    /// The copy has the name of the original. In its folder the build uses the original and reports
    /// it.
    func testACopyIsNeverWrittenOverTheOriginal() throws {
        let url = try write(TypFixture.source)
        let before = try String(contentsOf: url, encoding: .utf8)

        let result = try XCTUnwrap(TypAugment.prepare(url, theme: .day, into: folder))

        XCTAssertEqual(result.url, url, "the build uses the original as it is")
        XCTAssertEqual(
            try String(contentsOf: url, encoding: .utf8),
            before,
            "and the original is byte for byte what it was"
        )
        XCTAssertNotNil(result.refusal, "silently building something else would be worse")
        XCTAssertEqual(result.added, [])
    }

    /// Each build has a copy of its own, with its theme.
    func testTheCopyGoesWhereTheBuildAsksForIt() throws {
        let url = try write(TypFixture.source)
        let scratch = folder.appendingPathComponent("build", isDirectory: true)

        let result = try XCTUnwrap(TypAugment.prepare(url, theme: .day, into: scratch))

        XCTAssertEqual(
            result.url.deletingLastPathComponent().standardizedFileURL,
            scratch.standardizedFileURL
        )
        XCTAssertNotEqual(result.url, url)
        XCTAssertNotNil(result.theme)
    }

    func testAStyleWithoutTheMarksGetsThem() throws {
        let url = try write(TypFixture.source)
        let result = try XCTUnwrap(TypAugment.prepare(url))

        XCTAssertEqual(result.added.count, MapMark.all.count)
        XCTAssertNil(result.refusal)

        let after = TypSource.parse(try String(contentsOf: result.url, encoding: .utf8))
        for mark in MapMark.all { XCTAssertTrue(mark.isDrawn(in: after), mark.what) }
    }

    /// A Baltic style keeps its bytes. The Cyrillic label of the marks is left out.
    func testAStyleInAPageKmapCannotReadKeepsItsBytesWithTheMarks() throws {
        let bytes: [UInt8] =
            Array("[_id]\nFID=7000\nProductCode=1\nCodePage=1257\n[end]\n".utf8)
            + Array("[_polygon]\nType=0x01\nXpm=\"0 0 1 0\"\n\"1 c #FF0000\"\nString=0x04,".utf8)
            + [0xC1, 0xE0, 0xEB, 0xF8] + Array("\n[end]\n".utf8)
        let url = folder.appendingPathComponent("baltic.txt")
        try Data(bytes).write(to: url)

        let result = try XCTUnwrap(TypAugment.prepare(url, into: folder.appendingPathComponent("build")))

        let written = [UInt8](try Data(contentsOf: result.url))
        XCTAssertEqual(Array(written.prefix(bytes.count)), bytes, "the style's own bytes, as they were")
        XCTAssertFalse(written.dropFirst(bytes.count).contains { $0 >= 0x80 }, "nothing the page cannot hold")
        let after = TypSource.parse(TypText(decoding: written).text)
        XCTAssertNotNil(after.section(.line, 0x0d))
        XCTAssertNotNil(after.section(.point, 0x660b))
    }

    /// Sections are only appended.
    func testEveryOriginalSectionSurvives() throws {
        let url = try write(TypFixture.source)
        let before = TypSource.parse(TypFixture.source)
        let result = try XCTUnwrap(TypAugment.prepare(url))
        let after = TypSource.parse(try String(contentsOf: result.url, encoding: .utf8))

        for kind in MapElementKind.allCases {
            XCTAssertTrue(
                before.codes(kind).isSubset(of: after.codes(kind)),
                "\(kind.rawValue) sections went missing"
            )
        }
        XCTAssertEqual(after.familyID, before.familyID)
        XCTAssertEqual(after.codePage, before.codePage)
        XCTAssertEqual(after.drawOrder.count, before.drawOrder.count)
        XCTAssertTrue(
            try String(contentsOf: result.url, encoding: .utf8)
                .hasPrefix(TypFixture.source.trimmingCharacters(in: .newlines)),
            "the original text must come first and unchanged"
        )
    }

    /// Nothing is appended.
    func testAStyleThatAlreadyDrawsThemIsLeftCompletelyAlone() throws {
        let mine =
            TypFixture.source + """

                [_line]
                Type=0x0d
                ; my own repair link, and it must survive
                Xpm="0 0 1 0"
                "a c #D40000"
                String=0x00,Repaired link
                [end]

                [_point]
                Type=0x660b
                DayXpm="2 2 1 1"
                "a c #D40000"
                "aa"
                "aa"
                String=0x00,Repaired link
                [end]

                [_point]
                Type=0x660a
                DayXpm="2 2 1 1"
                "a c #D40000"
                "aa"
                "aa"
                String=0x00,Via ferrata
                [end]

                """
        let url = try write(mine)
        let result = try XCTUnwrap(TypAugment.prepare(url))

        XCTAssertEqual(result.added, [])
        XCTAssertEqual(result.url, url, "the build must compile the file as it stands")
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), mine)
    }

    func testTheOriginalIsNeverWrittenTo() throws {
        let url = try write(TypFixture.source)
        let before = try Data(contentsOf: url)
        let result = try XCTUnwrap(TypAugment.prepare(url))

        XCTAssertNotEqual(result.url, url)
        XCTAssertEqual(try Data(contentsOf: url), before)
        XCTAssertFalse(
            TypLibrary.mayWrite(to: result.url),
            "the augmented copy is a build artefact, not a library entry"
        )
    }

    func testAStyleWithNoTypAtAllIsNotAProblem() {
        XCTAssertNil(TypAugment.prepare(nil))
        XCTAssertNil(TypAugment.prepare(folder.appendingPathComponent("nothing.txt")))
    }

    /// The compiler refuses a note after the level, as in files of old versions of kmap.
    func testANoteBehindADrawOrderLevelIsMendedForTheBuild() {
        let damaged = """
            [_drawOrder]
            Type=0x16,1
            Type=0x30,9  ; added by kmap
            [end]

            [_polygon]
            Type=0x30
            Xpm="0 0 1 0"
            "1 c #FF00FF"  ; a comment here is fine
            [end]
            """
        let mended = DrawOrderTable.withoutTrailingNotes(damaged)
        XCTAssertTrue(mended.contains("Type=0x30,9\n"), "the entry keeps its level")
        XCTAssertFalse(mended.contains("added by kmap"))
        XCTAssertTrue(
            mended.contains("\"1 c #FF00FF\"  ; a comment here is fine"),
            "only the draw-order table is touched"
        )
    }

    /// Byte for byte.
    func testAnUndamagedTypIsNotRewritten() {
        let clean = "[_drawOrder]\nType=0x16,1\n[end]\n"
        XCTAssertEqual(DrawOrderTable.withoutTrailingNotes(clean), clean)
    }

    /// Grass stays under the tints. The wood and the orchard go over them in their order, and what
    /// was over the tints stays on top.
    func testWoodsGoOverTheSettlementTintsAndOpenGroundStaysUnder() throws {
        let url = try write(Self.settled)
        let scratch = folder.appendingPathComponent("build", isDirectory: true)

        let result = try XCTUnwrap(TypAugment.prepare(url, into: scratch))
        let order = levels(in: try String(contentsOf: result.url, encoding: .utf8))

        XCTAssertTrue(result.woodsLaidOver)
        XCTAssertEqual(order[0x27], 1)
        XCTAssertEqual(order[0x55], 3, "a meadow does not move")
        XCTAssertEqual(order[0x10], 4, "the tints right over it")
        XCTAssertEqual(order[0x03], 4)
        XCTAssertEqual(order[0x59], 5, "the wood's floor over the tints")
        XCTAssertEqual(order[0x50], 6, "and its symbols over the floor, as they were")
        XCTAssertEqual(order[0x4e], 6, "an orchard with them")
        XCTAssertEqual(order[0x1a], 7, "a cemetery stays over the wood")
        XCTAssertEqual(order[0x13], 8)
        XCTAssertEqual(
            try String(contentsOf: url, encoding: .utf8),
            Self.settled,
            "the file the user owns is not written to"
        )
    }

    /// CRLF is read alike on every platform, and the copy has 1 kind of line ends.
    func testACRLFFileIsArrangedAlikeEverywhere() throws {
        let url = try write(Self.settled.replacingOccurrences(of: "\n", with: "\r\n"))
        let scratch = folder.appendingPathComponent("build", isDirectory: true)

        let result = try XCTUnwrap(TypAugment.prepare(url, into: scratch))
        let written = try String(contentsOf: result.url, encoding: .utf8)

        XCTAssertTrue(result.woodsLaidOver)
        XCTAssertEqual(levels(in: written)[0x59], 5)
        XCTAssertFalse(written.unicodeScalars.contains("\r"), "no ending of the other kind")
    }

    /// The copy declares UTF-8 first, so mkgmap does not read the CodePage line.
    func testACodePageLineMkgmapCannotReadIsGoneRound() throws {
        let url = try write("[_id]\nCodePage=1252 ;western\nFID=6324\n[end]\n")
        let result = try XCTUnwrap(TypAugment.prepare(url, into: folder.appendingPathComponent("build")))
        XCTAssertNotEqual(result.url, url)
        XCTAssertTrue(try String(contentsOf: result.url, encoding: .utf8).hasPrefix(TypEncoder.codingLine))
    }

    /// mkgmap writes a day picture for every point, so the night picture is used by day too.
    func testAPointDrawnByNightAloneIsGivenADayInTheBuild() throws {
        let url = try write(
            "[_id]\nFID=6324\n[end]\n[_point]\nType=0x04\nNightXpm=\"1 1 1 1\"\n\"a c #00FF00\"\n\"a\"\n[end]\n"
        )
        let result = try XCTUnwrap(TypAugment.prepare(url, into: folder.appendingPathComponent("build")))
        let point = TypSource.parse(try String(contentsOf: result.url, encoding: .utf8)).section(.point, 0x400)
        XCTAssertEqual(point?.xpm?.colours, ["#00FF00"])
    }
}

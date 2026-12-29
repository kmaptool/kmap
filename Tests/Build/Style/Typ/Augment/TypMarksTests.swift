import XCTest

@testable import kmap

final class TypMarksTests: XCTestCase {
    private func marks(_ text: String) -> TypMarks { TypMarks(in: TypSource.parse(text), rules: nil) }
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

    func testNoMarkIsAddedUnlessWanted() {
        XCTAssertTrue(TypMarks().sections(byteForByte: false).isEmpty)
        XCTAssertTrue(marks(StyleAssets.mapMarks).sections(byteForByte: false).isEmpty, "the style draws them all")
        XCTAssertEqual(marks("").sections(byteForByte: false).count, MapMark.all.count)
    }

    func testAMovedMarkHasItsNewNumber() throws {
        let made = marks("[_line]\nType=0x0d\nXpm=\"0 0 1 0\"\n\"a c #606060\"\nString=0x00,Pedestrian street\n[end]\n")
        let new = try XCTUnwrap(made.moved[.line]?[0x0d])
        let sections = made.sections(byteForByte: false).joined(separator: "\n")
        XCTAssertNotNil(TypSource.parse(sections).section(.line, new))
        XCTAssertNil(TypSource.parse(sections).section(.line, 0x0d))
        XCTAssertTrue(made.notes[0].hasPrefix(TypeMeaning.hex(new)), made.notes[0])
        XCTAssertTrue(made.notes[0].contains("moved off 0x0d"), made.notes[0])
    }

    /// Such a page has no Cyrillic: the line of the label is dropped, the rest stays.
    func testAPageKeptByteForByteLosesOnlyTheLinesItCannotHold() {
        let all = marks("").sections(byteForByte: false)
        let kept = marks("").sections(byteForByte: true)
        XCTAssertEqual(kept.count, all.count)
        for (kept, all) in zip(kept, all) {
            let fits = all.components(separatedBy: "\n").filter { $0.unicodeScalars.allSatisfy { $0.value <= 0xFF } }
            XCTAssertEqual(kept, fits.joined(separator: "\n"))
            XCTAssertNotEqual(kept, all)
        }
    }

    /// 2 marks on 1 number would have 1 picture.
    func testEachMovedMarkGetsANumberOfItsOwn() throws {
        let taken = ["0a", "0b"].map {
            "[_point]\nType=0x66\nSubType=0x\($0)\nDayXpm=\"1 1 1 1\"\n\"a c #000000\"\n\"a\"\nString=0x00,Wood\n[end]\n"
        }
        let moved = try XCTUnwrap(marks(taken.joined()).moved[.point])
        XCTAssertEqual(moved.count, 2)
        XCTAssertEqual(Set(moved.values).count, 2)
    }

    /// A pedestrian street of the style on 0x0d stays, and the mark goes to a free number.
    func testAMarkMovesOffANumberTheStyleMeansSomethingElseBy() throws {
        let theirs =
            TypFixture.source + """

                [_line]
                Type=0x0d
                Xpm="0 0 1 0"
                "a c #FEFEFE"
                String=0x00,Pedestrian street
                [end]

                """
        let result = try XCTUnwrap(TypAugment.prepare(try write(theirs)))
        let moved = try XCTUnwrap(result.moved[.line]?[0x0d])
        XCTAssertNotEqual(moved, 0x0d)
        XCTAssertTrue(
            TypMarks.routableLines.contains(moved),
            "a link the receiver will not route on is not a repair link"
        )

        let after = TypSource.parse(try String(contentsOf: result.url, encoding: .utf8))
        XCTAssertEqual(
            after.section(.line, 0x0d)?.englishLabel,
            "Pedestrian street",
            "their own drawing is untouched"
        )
        XCTAssertEqual(
            after.section(.line, moved)?.englishLabel,
            "Repaired link",
            "the mark is drawn where it moved"
        )
    }

    /// Free in the style and in the rules of kmap, or the footways on it would have the dashes of
    /// the link.
    func testTheLinkMovesPastTheNumbersOurOwnRulesEmit() throws {
        let theirs =
            TypFixture.source + """

                [_line]
                Type=0x0d
                Xpm="0 0 1 0"
                "a c #FEFEFE"
                String=0x00,Pedestrian street
                [end]

                """
        // Every routing number but 0x13 is in use, as in the rules of kmap.
        let rules = folder.appendingPathComponent("rules", isDirectory: true)
        try FileManager.default.createDirectory(at: rules, withIntermediateDirectories: true)
        let used = (0x01...0x16).filter { $0 != 0x13 }
            .map { String(format: "highway=x [0x%02x resolution 23]", $0) }
        try used.joined(separator: "\n").write(
            to: rules.appendingPathComponent("lines"),
            atomically: true,
            encoding: .utf8
        )

        let result = try XCTUnwrap(TypAugment.prepare(try write(theirs), rules: rules))
        XCTAssertEqual(
            result.moved[.line]?[0x0d],
            0x13,
            "the one routing number nothing else means"
        )
    }

    /// A style with the link and without the mark keeps its link.
    func testOnlyWhatIsMissingIsAdded() throws {
        // With the label of kmap it is the repair link, in the look of the style.
        let half =
            TypFixture.source + """

                [_line]
                Type=0x0d
                ; my own repair link
                Xpm="0 0 1 0"
                "a c #D40000"
                String=0x00,Repaired link
                [end]

                """
        let result = try XCTUnwrap(TypAugment.prepare(try write(half)))

        XCTAssertEqual(result.added.count, MapMark.all.count - 1)
        XCTAssertFalse(result.added.contains { $0.contains("0x0d") }, "\(result.added)")

        let after = TypSource.parse(try String(contentsOf: result.url, encoding: .utf8))
        XCTAssertEqual(
            after.section(.line, 0x0d)?.englishLabel,
            "Repaired link",
            "the style's own link must survive"
        )
        XCTAssertNotNil(after.section(.point, 0x660b))
    }
}

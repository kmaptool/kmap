import XCTest

@testable import kmap

final class MapMarkTests: XCTestCase {
    private func source(_ label: String, header: String = "") -> TypSource {
        TypSource.parse(
            header + "[_point]\nType=0x66\nSubType=0x0a\nDayXpm=\"1 1 1 1\"\n\"a c #000000\"\n\"a\"\n"
                + "String=0x00,\(label)\n[end]\n"
        )
    }

    func testASectionWithAnotherMeaningIsNoMark() {
        let end = MapMark.ferrataEnd
        XCTAssertTrue(end.isDrawn(in: source("Via ferrata")))
        XCTAssertFalse(end.isDrawn(in: source("Wood")))
        XCTAssertFalse(end.isDrawn(in: source("Via ferrata"), on: 0x7f00))
        XCTAssertTrue(end.isDrawn(in: source("Climbing", header: "; \(StylePort.forOurNumbers)\n")))
    }

    func testARuleOfAMarkIsKnownByItsTag() {
        XCTAssertTrue(MapMark.isDrawn(by: "kmap:ferrata_end=yes [0x660a resolution 22 continue]"))
        XCTAssertTrue(MapMark.isDrawn(by: "kmap:repair=* [0x660b resolution 22]"))
        XCTAssertFalse(MapMark.isDrawn(by: "kmap:mil_edge=yes [0x17 resolution 22]"))
    }

    /// A sheet may put a wood on a number that the borrowed TYP leaves to the receiver.
    func testAMarkLeavesANumberOfOtherRules() throws {
        let rules = FileManager.default.temporaryDirectory.appendingPathComponent("mark-\(UUID().uuidString)")
        addTeardownBlock { FileTools.removeIfPresent(rules) }
        Folders.ensure(rules)
        let own = "kmap:ferrata_end=yes [0x660a resolution 22 continue]\n",
            points = rules.appendingPathComponent("points")
        try FileTools.write(own, to: points)
        XCTAssertTrue(TypMarks(in: TypSource.parse(""), rules: rules).moved.isEmpty)
        try FileTools.write(own + "natural=wood [0x660a resolution 24]\na=b [0x7f resolution 24]\n", to: points)
        let marks = TypMarks(in: TypSource.parse(""), rules: rules)
        XCTAssertEqual(marks.moved, [.point: [0x660a: 0x7e00]])
        XCTAssertEqual(marks.wanted.map(\.code), [0x0d, 0x660b, 0x7e00])
    }

    /// Else a build would compile a damaged TYP.
    func testTheSectionsOfTheMarksAreWellFormed() throws {
        let source = TypSource.parse(StyleAssets.mapMarks)
        XCTAssertEqual(source.sections.map(\.code).sorted(), [0x0d, 0x660a, 0x660b])

        let link = try XCTUnwrap(source.section(.line, 0x0d))
        let mark = try XCTUnwrap(source.section(.point, 0x660b))
        let climber = try XCTUnwrap(source.section(.point, 0x660a))

        // The link is a dashed band; the mark is a full-size badge.
        XCTAssertEqual(link.picture?.width, 32)
        XCTAssertEqual(mark.picture?.width, 20)
        XCTAssertEqual(mark.picture?.height, 20)

        // Both have names in English and Russian. A receiver in another language uses the English
        // one.
        for section in [link, mark, climber] {
            XCTAssertNotNil(section.englishLabel, section.hex)
            XCTAssertNotNil(section.russianLabel, section.hex)
        }

        // A picture must agree with its header, or the pixels have wrong colours.
        for section in [link, mark, climber] {
            guard let picture = section.picture else { continue }
            XCTAssertEqual(picture.palette.count, picture.declaredColours, section.hex)
            XCTAssertEqual(picture.rows.count, picture.height, section.hex)
        }
    }

    func testEveryMarkHasASection() {
        XCTAssertEqual(MapMark.all.map(\.code).sorted(), [0x0d, 0x660a, 0x660b])
        for entry in MapMark.all {
            XCTAssertNotNil(
                TypSource.parse(StyleAssets.mapMarks)
                    .section(entry.kind, entry.code),
                TypeMeaning.hex(entry.code)
            )
        }
    }
}

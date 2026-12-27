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

    /// 2 marks on 1 number would have 1 picture.
    func testEachMovedMarkGetsANumberOfItsOwn() throws {
        let taken = TypSource.parse(
            ["0a", "0b"].map {
                "[_point]\nType=0x66\nSubType=0x\($0)\nDayXpm=\"1 1 1 1\"\n\"a c #000000\"\n\"a\"\nString=0x00,Wood\n[end]\n"
            }.joined()
        )
        let moved = try XCTUnwrap(TypAugment.marks(in: taken, rules: nil).moved[.point])
        XCTAssertEqual(moved.count, 2)
        XCTAssertEqual(Set(moved.values).count, 2)
    }

    /// A sheet may put a wood on a number that the borrowed TYP leaves to the receiver.
    func testAMarkLeavesANumberOfOtherRules() throws {
        let rules = FileManager.default.temporaryDirectory.appendingPathComponent("mark-\(UUID().uuidString)")
        addTeardownBlock { FileTools.removeIfPresent(rules) }
        Paths.ensure(rules)
        let own = "kmap:ferrata_end=yes [0x660a resolution 22 continue]\n",
            points = rules.appendingPathComponent("points")
        try FileTools.write(own, to: points)
        XCTAssertTrue(TypAugment.marks(in: TypSource.parse(""), rules: rules).moved.isEmpty)
        try FileTools.write(own + "natural=wood [0x660a resolution 24]\na=b [0x7f resolution 24]\n", to: points)
        let marks = TypAugment.marks(in: TypSource.parse(""), rules: rules)
        XCTAssertEqual(marks.moved, [.point: [0x660a: 0x7e00]])
        XCTAssertEqual(marks.wanted.map(\.code), [0x0d, 0x660b, 0x7e00])
    }
}

import XCTest

@testable import kmap

final class RecoveredSheetTests: XCTestCase {
    private func typ(_ sections: String) throws -> TypSource { try XCTUnwrap(TypSource.parse(sections)) }

    private func area(_ number: String, _ colour: String) -> String {
        "[_polygon]\nType=\(number)\nXpm=\"0 0 1 0\"\n\"1 c \(colour)\"\n[end]\n"
    }

    func testTheNumbersWithAPictureAreKnown() throws {
        let source = try typ(area("0x01", "#102030") + area("0x02", "none") + area("0x10f01", "#102030"))
        XCTAssertEqual(RecoveredSheet(text: "x", typ: source).pictures, [.polygon: [0x01, 0x10f01]])
        XCTAssertTrue(RecoveredSheet(text: "x", typ: nil).pictures.isEmpty)
    }

    func testTheRulesAreOthersForAnotherTextOrOtherPictures() throws {
        let one = try typ(area("0x01", "#102030")), recoloured = try typ(area("0x01", "#302010"))
        let other = try typ(area("0x02", "#102030"))
        let sheets = [
            RecoveredSheet(text: "x", typ: nil), RecoveredSheet(text: "y", typ: nil),
            RecoveredSheet(text: "x", typ: one), RecoveredSheet(text: "x", typ: other)
        ]
        XCTAssertEqual(Set(sheets.map(\.fingerprint)).count, sheets.count)
        XCTAssertEqual(sheets[2].fingerprint, RecoveredSheet(text: "x", typ: recoloured).fingerprint)
    }
}

import XCTest

@testable import kmap

final class LabelNoteTests: XCTestCase {
    func testTheNoteIsLeftOutWhereTheNameSaysIt() {
        XCTAssertEqual(
            LabelNote(note: "well", alone: "Well").rules(for: "a=b", type: "[0x01]"),
            """
            a=b & \(JavaPattern.nameSaying("well")) { name '${name}' }
            a=b & name=* { name '${name} (well)' } [0x01]
            a=b & name!=* { name 'Well' } [0x01]
            """
        )
        let lines = LabelNote(note: "undrinkable", alone: "Well", stem: "undrink").rules(for: "a=b")
        XCTAssertTrue(lines.hasPrefix("a=b & \(JavaPattern.nameSaying("undrink")) {"), "by the start of the word")
        XCTAssertFalse(lines.contains("[0x"))
    }
}

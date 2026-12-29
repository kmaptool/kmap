import XCTest

@testable import kmap

final class PluralFormTests: XCTestCase {
    func testEnglishHasTwoFormsAndRussianFour() {
        XCTAssertEqual(PluralForm.name(for: 1, in: .en), "one")
        XCTAssertEqual(PluralForm.name(for: 0, in: .en), "other")
        XCTAssertEqual(PluralForm.name(for: 2, in: .en), "other")

        // 21 has the form of 1.
        XCTAssertEqual(PluralForm.name(for: 1, in: .ru), "one")
        XCTAssertEqual(PluralForm.name(for: 21, in: .ru), "one")
        XCTAssertEqual(PluralForm.name(for: 101, in: .ru), "one")
        XCTAssertEqual(PluralForm.name(for: 2, in: .ru), "few")
        XCTAssertEqual(PluralForm.name(for: 24, in: .ru), "few")
        XCTAssertEqual(PluralForm.name(for: 5, in: .ru), "many")
        XCTAssertEqual(PluralForm.name(for: 0, in: .ru), "many")
        // 11 to 14 are an exception.
        XCTAssertEqual(PluralForm.name(for: 11, in: .ru), "many")
        XCTAssertEqual(PluralForm.name(for: 12, in: .ru), "many")
        XCTAssertEqual(PluralForm.name(for: 14, in: .ru), "many")
        XCTAssertEqual(PluralForm.name(for: 111, in: .ru), "many")
    }
}

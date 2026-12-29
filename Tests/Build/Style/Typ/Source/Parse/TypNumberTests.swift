import XCTest

@testable import kmap

final class TypNumberTests: XCTestCase {
    /// As `Integer.decode` of Java: a number without a prefix is decimal.
    func testNumbersAreReadAsMkgmapReadsThem() {
        XCTAssertEqual(TypNumber.decoded("0x2f"), 0x2f)
        XCTAssertEqual(TypNumber.decoded("47"), 47)
        XCTAssertEqual(TypNumber.decoded("#2F"), 0x2f)
        XCTAssertEqual(TypNumber.decoded("017"), 0o17)
        XCTAssertEqual(TypNumber.decoded("-3"), -3)
        XCTAssertNil(TypNumber.decoded("2f"))
        XCTAssertNil(TypNumber.decoded("--3"))
        XCTAssertNil(TypNumber.decoded(""))
        let source = TypSource.parse("[_id]\nCodePage=0x04E3\n[end]\n[_line]\nType=47\n[end]")
        XCTAssertEqual(source.codePage, 1251)
        XCTAssertEqual(source.sections.map(\.code), [0x2f])
        XCTAssertEqual(
            TypText(decoding: Array("CodePage=0x04E3\nString=0x19,".utf8) + [0xCB]).text,
            "CodePage=0x04E3\nString=0x19,\u{41B}"
        )
    }
}

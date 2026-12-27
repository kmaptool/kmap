import XCTest

@testable import kmap

final class SummitHeightTests: XCTestCase {
    func testAHeightIsTakenHoweverOSMSpellsIt() {
        XCTAssertEqual(SummitHeight.metres("1527"), 1527)
        XCTAssertEqual(SummitHeight.metres("1527.4"), 1527.4)
        XCTAssertEqual(SummitHeight.metres("1527 m"), 1527)
        XCTAssertEqual(SummitHeight.metres("1527m"), 1527)
        XCTAssertEqual(SummitHeight.metres("1 527"), 1527)
        XCTAssertEqual(SummitHeight.metres("1\u{202F}527"), 1527, "a narrow space")
        XCTAssertEqual(SummitHeight.metres("1\u{A0}527"), 1527)
        XCTAssertEqual(SummitHeight.metres("1527\u{200B}"), 1527, "a zero-width space")
        XCTAssertEqual(SummitHeight.metres("1527 metres"), 1527)
        XCTAssertEqual(SummitHeight.metres("1527,4"), 1527.4)
    }

    func testAHeightDeclaredInFeetIsConverted() {
        XCTAssertEqual(SummitHeight.metres("5000 ft"), 1524)
        XCTAssertEqual(SummitHeight.metres("5000'"), 1524)
        XCTAssertEqual(SummitHeight.metres("5000 feet"), 1524)
        XCTAssertEqual(SummitHeight.metres("5000ft"), 1524)
        XCTAssertEqual(SummitHeight.metres("14,505 ft")!, 4421.124, accuracy: 1e-9)
        // The value of `ele:ft` has no unit.
        XCTAssertEqual(SummitHeight.metres(feet: "14505")!, 4421.124, accuracy: 1e-9)
        XCTAssertEqual(SummitHeight.metres(feet: "14,505")!, 4421.124, accuracy: 1e-9)
        XCTAssertNil(SummitHeight.metres(feet: "high"))
    }

    /// A comma groups thousands in America and is the decimal point in Europe.
    func testACommaIsReadTheWayTheMapperMeantIt() {
        XCTAssertEqual(SummitHeight.metres("1,527"), 1527)
        // Too high for metres, so feet: Mount Whitney.
        XCTAssertEqual(SummitHeight.metres("14,505")!, 4421.124, accuracy: 1e-9)
        XCTAssertEqual(SummitHeight.metres("1,527.4"), 1527.4)
        XCTAssertEqual(SummitHeight.metres("1527,4"), 1527.4)
        XCTAssertEqual(SummitHeight.metres("1,5"), 1.5)
        XCTAssertEqual(SummitHeight.metres("-1,5"), -1.5)
        XCTAssertNil(SummitHeight.metres("1,52,7"))
    }

    func testNonsenseIsNoHeight() {
        XCTAssertNil(SummitHeight.metres(nil))
        XCTAssertNil(SummitHeight.metres(""))
        XCTAssertNil(SummitHeight.metres("   "))
        XCTAssertNil(SummitHeight.metres("high"))
        XCTAssertNil(SummitHeight.metres("99999"))  // above any real summit, in any unit
        XCTAssertNil(SummitHeight.metres("29600"))  // just above Everest in feet
        XCTAssertNil(SummitHeight.metres("-9999"))
    }

    func testGroundBelowSeaLevelIsAHeightLikeAnyOther() {
        XCTAssertEqual(SummitHeight.metres("-430"), -430)  // dry ground below sea level
    }

    func testOnlyDecimalNumbersAreRead() {
        for text in ["0x10", "1e3", "inf", "nan", "1527 (2)", ">360"] { XCTAssertNil(SummitHeight.metres(text), text) }
        XCTAssertEqual(SummitHeight.metres("0,500"), 0.5)
        XCTAssertEqual(SummitHeight.metres("-0,500"), -0.5)
        XCTAssertEqual(SummitHeight.metres("1527 \u{43C}"), 1527, "in Cyrillic")
        XCTAssertEqual(SummitHeight.metres("+1527"), 1527)
    }
}

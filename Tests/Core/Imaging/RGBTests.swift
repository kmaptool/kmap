import XCTest

@testable import kmap

final class RGBTests: XCTestCase {
    func testAColourIsReadWithOrWithoutItsSignAndAlpha() {
        let orange = RGB(red: 0xFF, green: 0x80, blue: 0x05)
        XCTAssertEqual(RGB(hex: "#FF8005"), orange)
        XCTAssertEqual(RGB(hex: " ff8005 "), orange)
        XCTAssertEqual(RGB(hex: "#FF800577"), orange)
        XCTAssertEqual(orange.hex, "#FF8005")
    }

    func testAnyOtherTextIsNoColour() {
        for text in ["", "#", "none", "#FFF", "+12345", "#-1234567", "#GG0000", "#FF80051"] {
            XCTAssertNil(RGB(hex: text), text)
        }
    }

    func testTheDistanceIsSquared() {
        XCTAssertEqual(RGB(red: 0, green: 10, blue: 3).distance(to: RGB(red: 2, green: 0, blue: 0)), 4 + 100 + 9)
    }
}

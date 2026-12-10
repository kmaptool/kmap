import XCTest

@testable import kmap

final class GarminTypeNumberTests: XCTestCase {
    func testOnlyANumberTheKindCanCarryIsValid() {
        XCTAssertTrue(GarminTypeNumber.isValid(0x2f03, for: .point))
        XCTAssertTrue(GarminTypeNumber.isValid(0x10f04, for: .polygon))
        XCTAssertFalse(GarminTypeNumber.isValid(0x2f03, for: .line))
        XCTAssertFalse(GarminTypeNumber.isValid(0x80, for: .polygon))
        XCTAssertFalse(GarminTypeNumber.isValid(0x2_0000, for: .point))
        // As mkgmap's GType.checkType.
        XCTAssertFalse(GarminTypeNumber.isValid(0x2f, for: .point))
        XCTAssertFalse(GarminTypeNumber.isValid(0x0b01, for: .point))
        XCTAssertTrue(GarminTypeNumber.isValid(0x0b00, for: .point))
        XCTAssertFalse(GarminTypeNumber.isValid(0x2f20, for: .point))
        XCTAssertTrue(GarminTypeNumber.isValid(0x2f1f, for: .point))
        XCTAssertTrue(GarminTypeNumber.isValid(0x4a3f, for: .point))
        XCTAssertFalse(GarminTypeNumber.isValid(0x4a40, for: .point))
        XCTAssertFalse(GarminTypeNumber.isValid(0x4a, for: .polygon))
        XCTAssertFalse(GarminTypeNumber.isValid(0x10f2f, for: .point))
        // mkgmap reads a polygon's 0xYY00 as 0xYY.
        XCTAssertTrue(GarminTypeNumber.isValid(0x0300, for: .polygon))
        XCTAssertEqual(GarminTypeNumber.spelled(0x0300, for: .polygon), 0x03)
        XCTAssertFalse(GarminTypeNumber.isValid(0x4a00, for: .polygon))
        XCTAssertFalse(GarminTypeNumber.isValid(0x0301, for: .polygon))
    }

    func testANumberIsTypedInHexWithOrWithoutItsPrefix() {
        XCTAssertEqual(GarminTypeNumber.parse("0x2f03"), 0x2f03)
        XCTAssertEqual(GarminTypeNumber.parse(" 2F03 "), 0x2f03)
        XCTAssertNil(GarminTypeNumber.parse("0x"))
        XCTAssertNil(GarminTypeNumber.parse("0"))
        XCTAssertNil(GarminTypeNumber.parse("road"))
    }
}

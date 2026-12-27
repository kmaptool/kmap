import XCTest

@testable import kmap

final class WaterTagsTests: XCTestCase {
    func testLakesReservoirsAndBanksAreWaterAndWetlandIsNot() {
        XCTAssertTrue(WaterTags.areWater(.natural, value: "water"))
        XCTAssertTrue(WaterTags.areWater(.landuse, value: "reservoir"))
        XCTAssertTrue(WaterTags.areWater(.landuse, value: "basin"))
        XCTAssertTrue(WaterTags.areWater(.waterway, value: "riverbank"))
        XCTAssertFalse(WaterTags.areWater(.natural, value: "wetland"), "wetland is ground")
        XCTAssertFalse(WaterTags.areWater(.natural, value: "glacier"), "a glacier keeps its contours")
        XCTAssertFalse(WaterTags.areWater(.waterway, value: "river"), "a line, not an area")
    }
}

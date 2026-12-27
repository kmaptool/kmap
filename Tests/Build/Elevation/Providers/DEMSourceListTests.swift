import XCTest

@testable import kmap

final class DEMSourceListTests: XCTestCase {
    func testTheIDsAreInTheOrderGiven() {
        XCTAssertEqual(DEMSourceList(" View3,,copernicus1 ").ids, ["view3", "copernicus1"])
        XCTAssertEqual(DEMSourceList("View3, fabdem1").text, "view3,fabdem1")
        XCTAssertEqual(DEMSourceList(" , ").ids, [])
        XCTAssertEqual(DEMSourceList("copernicus1,gedtm1,Copernicus,view3").ids, ["copernicus1", "gedtm1", "view3"])
    }

    func testTheIDsOfOlderSettingsAreRead() {
        XCTAssertEqual(DEMSourceList("Copernicus, copernicus90").ids, ["copernicus1", "copernicus3"])
    }

    func testAnIDIsMatchedWhole() {
        XCTAssertEqual(DEMSourceList("copernicus1, view3,fabdem1,gedtm1,copernicus90").unknown, [])
        XCTAssertEqual(DEMSourceList("view1,view2,srtm1,mars").unknown, ["view2", "srtm1", "mars"])
        for source in DEMSources.all { XCTAssertEqual(DEMSources.named(source.sourceID)?.label, source.label) }
        XCTAssertNil(DEMSources.named("copernicus"))
    }

    func testEveryIDIsNamed() {
        XCTAssertEqual(DEMSourceList.knownIDs, "copernicus1, copernicus3, fabdem1, gedtm1, view1 or view3")
    }
}

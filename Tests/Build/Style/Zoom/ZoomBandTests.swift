import XCTest

@testable import kmap

final class ZoomBandTests: XCTestCase {
    func testABandIsReadAndPutInPlaceOfAnother() {
        let line = "a=b [0x01 resolution 18-21 continue]"
        XCTAssertEqual(ZoomBand(of: line), ZoomBand(low: 18, high: 21))
        XCTAssertEqual(ZoomBand(low: 16, high: 21).replacing(in: line), "a=b [0x01 resolution 16-21 continue]")
        for plain in ["a=b [0x01 resolution 18]", "a=b [0x01]", "a=b [0x01 resolution 99999999999999999999-1]"] {
            XCTAssertNil(ZoomBand(of: plain))
        }
        XCTAssertEqual(ZoomBand(low: 1, high: 2).replacing(in: "a=b [0x01 resolution 18]"), "a=b [0x01 resolution 18]")
    }
}

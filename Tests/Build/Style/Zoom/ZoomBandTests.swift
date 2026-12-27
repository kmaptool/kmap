import XCTest

@testable import kmap

final class ZoomBandTests: XCTestCase {
    func testBandsAreJoinedAndTheWiderReachesFurtherOut() {
        let far = ZoomBand(low: 16, high: 18), near = ZoomBand(low: 21, high: 24)
        XCTAssertEqual(far.joined(with: near), ZoomBand(low: 16, high: 24))
        XCTAssertEqual(near.joined(with: far), ZoomBand(low: 16, high: 24))
        XCTAssertTrue(ZoomBand(low: 20, high: 24).isWider(than: near))
        XCTAssertFalse(near.isWider(than: near))
        XCTAssertFalse(far.isWider(than: near), "not as close")
    }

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

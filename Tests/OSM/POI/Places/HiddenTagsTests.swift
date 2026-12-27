import XCTest

@testable import kmap

final class HiddenTagsTests: XCTestCase {
    func testAPairHidesItsValueAndAStarTheWholeKey() {
        let hidden = HiddenTags(["amenity=bench", "barrier=*", " shop = bakery , tourism = * ", "ref=a=b"])
        for (key, value) in [
            ("amenity", "bench"), ("barrier", "gate"), ("shop", "bakery"), ("tourism", "x"), ("ref", "a=b")
        ] {
            XCTAssertTrue(hidden.hides(key, value), key)
        }
        for (key, value) in [("amenity", "cafe"), ("shop", "x"), ("name", "bench")] {
            XCTAssertFalse(hidden.hides(key, value), key)
        }
    }

    func testSomethingWithoutAnEqualsSignHidesNothing() {
        XCTAssertFalse(HiddenTags(["nonsense", ""]).hides("nonsense", "yes"))
    }
}

import XCTest

@testable import kmap

final class DEMSourceFlagTests: XCTestCase {
    func testOnlyAListOfKnownSourcesPasses() {
        XCTAssertNil(DEMSourceFlag.refusal(of: "copernicus1,view3"))
        XCTAssertEqual(DEMSourceFlag.refusal(of: "mars,view3,moon"), "--sources: source not found: mars, moon")
        XCTAssertEqual(DEMSourceFlag.refusal(of: ""), "--sources: the list is empty")
    }
}

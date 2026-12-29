import XCTest

@testable import kmap

final class TestRunTests: XCTestCase {
    func testATestRunKnowsItIsOne() {
        XCTAssertTrue(TestRun.isOn, "a dialog would open, and the real settings would be written")
        XCTAssertEqual(Paths.root, TestRun.root)
    }
}

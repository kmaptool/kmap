import XCTest

@testable import kmap

final class MeasuredTests: XCTestCase {
    func testADebugBuildMeasures() {
        XCTAssertTrue(Measured.isOn)
    }

    func testATimingLineIsOnlyWrittenForWorkThatCostSomething() {
        XCTAssertNil(Measured.line("instant", since: Date()))
        let line = try? XCTUnwrap(
            Measured.line(
                "traced the contours",
                since: Date().addingTimeInterval(-3)
            )
        )
        XCTAssertTrue(line?.contains("traced the contours") ?? false, line ?? "nothing")
        XCTAssertTrue(line?.contains("3.0 s") ?? false, line ?? "nothing")
        XCTAssertNotNil(
            Measured.line(
                "quick",
                since: Date().addingTimeInterval(-0.05),
                atLeast: 0.01
            )
        )
    }
}

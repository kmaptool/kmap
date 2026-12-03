import XCTest

@testable import kmap

final class StepClockTests: XCTestCase {
    func testAStepLongEnoughGetsALineAndAShortOneNone() throws {
        try XCTSkipUnless(Measured.reported)
        let lines = Locked<[String]>([])
        var all = StepClock(indent: "> ", atLeast: 0) { line in lines.withLock { $0.append(line) } }
        all.took("first")
        all.took("second")
        var long = StepClock(atLeast: 3600) { line in lines.withLock { $0.append(line) } }
        long.took("third")
        let heard = lines.withLock { $0 }
        XCTAssertEqual(heard.count, 2)
        XCTAssertTrue(heard[0].contains("> first") && heard[1].contains("> second"), "\(heard)")
    }
}

import XCTest

@testable import kmap

final class ZoomRungLabelTests: XCTestCase {
    func testARungHasItsNumberAndIsOnTheLadder() {
        let rungs = ZoomRungs(levels: LevelsProfile.smooth.levels), last = rungs.bits.count - 1
        let label = ZoomRungLabel(rungs: rungs)
        XCTAssertTrue(label.name(1).contains("1"))
        XCTAssertEqual(label.name(99), label.name(last))
        XCTAssertEqual(label.name(-5), label.name(0))
        XCTAssertTrue(label.startsAt(rung: 2).contains("2"))
        XCTAssertTrue(label.stopsAt(rung: 3).contains("3"))
        XCTAssertNotEqual(label.startsAt(rung: 2), label.stopsAt(rung: 2))
    }

    func testTheScaleIsAfterTheLevel() throws {
        let rungs = ZoomRungs(levels: LevelsProfile.smooth.levels), label = ZoomRungLabel(rungs: rungs)
        let scale = try XCTUnwrap(ZoomRungs.scale(bits: rungs.bits[2]))
        for text in [label.name(2), label.startsAt(rung: 2), label.stopsAt(rung: 2)] {
            XCTAssertTrue(text.hasSuffix("  \u{B7}  " + scale), text)
        }
    }
}

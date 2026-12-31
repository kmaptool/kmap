import XCTest

@testable import kmap

/// The colour columns narrow before the field names. A hex value stays whole where it fits.
/// `async`, as the test list on Linux cannot name a synchronous main-actor method.
@MainActor
final class TypeEditColumnsTests: XCTestCase {
    func testTheSlotsNarrowFirstAndTheRowFits() async {
        let wide = TypeEditColumns(width: 109)
        XCTAssertEqual([wide.label, wide.half], [23, 18])
        for width in 52...109 {
            let columns = TypeEditColumns(width: width)
            XCTAssertEqual(columns.label, 23, "\(width)")
            XCTAssertGreaterThanOrEqual(columns.half, 13, "\(width)")
            XCTAssertLessThanOrEqual(2 + columns.label + 2 * columns.half + 1, width, "\(width)")
        }
        let narrow = TypeEditColumns(width: 40)
        XCTAssertEqual(narrow.half, 13)
        XCTAssertLessThan(narrow.label, 23)
        XCTAssertLessThanOrEqual(2 + narrow.label + 2 * narrow.half + 1, 40)
    }
}

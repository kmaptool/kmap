import XCTest

@testable import kmap

final class OutputStepTests: XCTestCase {
    /// With no search index the writing follows the take-in at once.
    func testACardFileWithNoIndexHasNoIndexPart() {
        let course = OutputPart.course(indexing: false)
        XCTAssertEqual(course.position(.takeIn, at: 1), course.position(.write), accuracy: 1e-12)
        let indexed = OutputPart.course(indexing: true)
        XCTAssertLessThan(indexed.position(.takeIn, at: 1), indexed.position(.write))
    }
}

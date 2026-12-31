import XCTest

@testable import kmap

final class DeletionQuestionTests: XCTestCase {
    func testAnAnswerClosesTheQuestion() {
        var open: DeletionQuestion<Int>?
        XCTAssertNil(open.take(.char("y"))?.subject)
        for (key, answer) in [(.char("y"), .yes), (.char("n"), .no), (.esc, .no)] as [(KeyEvent, YesNo.Answer)] {
            open = DeletionQuestion(subject: 7)
            let other = open.take(.char("x"))
            XCTAssertEqual(other?.subject, 7)
            XCTAssertNil(other?.answer)
            XCTAssertEqual(open.take(.ctrl("c"))?.answer, .quit)
            XCTAssertNotNil(open)
            let made = open.take(key)
            XCTAssertEqual(made?.answer, answer)
            XCTAssertEqual(made?.subject, 7)
            XCTAssertNil(open)
        }
    }
}

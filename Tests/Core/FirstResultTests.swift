import XCTest

@testable import kmap

final class FirstResultTests: XCTestCase {
    func testEachElementIsAskedOnceUpToTheFirstAnswer() {
        var asked: [Int] = []
        let found = [1, 2, 3, 4].firstResult { number -> String? in
            asked.append(number)
            return number > 2 ? "\(number)" : nil
        }
        XCTAssertEqual(found, "3")
        XCTAssertEqual(asked, [1, 2, 3])
    }

    func testNoAnswerIsNil() {
        XCTAssertNil([1, 2].firstResult { _ in Int?.none })
    }
}

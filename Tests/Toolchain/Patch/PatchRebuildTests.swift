import XCTest

@testable import kmap

final class PatchRebuildTests: XCTestCase {
    func testTheLastCallerToLeaveIsTold() {
        let renewal = PatchRebuild(id: UUID(), task: Task { (true, nil) })
        XCTAssertTrue(renewal.join())
        XCTAssertFalse(renewal.leave())
        XCTAssertTrue(renewal.leave(), "the 1 who made it, and the 1 who joined")
        XCTAssertFalse(renewal.join(), "once all have left it is being stopped")
    }
}

import XCTest

@testable import kmap

final class SweptOnceTests: XCTestCase {
    func testAFolderIsSweptAgainOnlyAfterAnHour() {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-swept-\(UUID().uuidString)"
        )
        var runs = 0
        let now = Date()
        SweptOnce.sweep(folder, now: now) { _ in runs += 1 }
        SweptOnce.sweep(folder, now: now.addingTimeInterval(60)) { _ in runs += 1 }
        XCTAssertEqual(runs, 1)
        SweptOnce.sweep(folder, now: now.addingTimeInterval(3700)) { _ in runs += 1 }
        XCTAssertEqual(runs, 2)
    }
}

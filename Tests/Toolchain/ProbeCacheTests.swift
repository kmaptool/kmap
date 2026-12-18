import XCTest

@testable import kmap

final class ProbeCacheTests: XCTestCase {
    func testAnAnswerIsFoundOnceUntilItIsForgotten() {
        let cache = ProbeCache<Int?>()
        var runs = 0
        func ask() -> Int? {
            cache.value {
                runs += 1
                return nil
            }
        }
        XCTAssertNil(ask())
        XCTAssertNil(ask())
        XCTAssertEqual(runs, 1, "nil is an answer too")
        cache.forget()
        _ = ask()
        XCTAssertEqual(runs, 2)
    }

    /// An install ends while a probe is still running.
    func testAnAnswerFoundBeforeAForgetIsNotKept() {
        let cache = ProbeCache<Int>()
        let first = cache.value {
            cache.forget()
            return 1
        }
        XCTAssertEqual(first, 1)
        XCTAssertEqual(cache.value { 2 }, 2)
        XCTAssertEqual(cache.value { 3 }, 2)
    }
}

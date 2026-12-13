import XCTest

@testable import kmap

final class InterruptsTests: XCTestCase {
    func testAnInterruptCancelsTheWorkWhoseCodeStands() async {
        let began = Locked(false)
        async let code = Interrupts.cancelling {
            began.withLock { $0 = true }
            while !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_000_000) }
            return 7
        }
        while !began.withLock({ $0 }) { try? await Task.sleep(nanoseconds: 1_000_000) }
        Interrupts.arrive(forcing: false)
        let ended = await code
        XCTAssertEqual(ended, 7)
    }

    func testWorkLeftAloneEndsByItself() async {
        let code = await Interrupts.cancelling { Task.isCancelled ? 1 : 3 }
        XCTAssertEqual(code, 3)
    }

    func testWorkOnItsOwnThreadsIsToldToStop() {
        let code = Interrupts.stopping { shouldStop in
            XCTAssertFalse(shouldStop())
            Interrupts.arrive(forcing: false)
            return shouldStop() ? 5 : 0
        }
        XCTAssertEqual(code, 5)
    }
}

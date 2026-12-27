import XCTest

@testable import kmap

/// The road repair waits for the elevation tiles through a gate.
final class GateTests: XCTestCase {
    func testAWaiterIsWokenWithTheValueAndALateAskerHasItAtOnce() async {
        let gate = Gate<Int>()
        let waiting = Task { await gate.value }
        try? await Task.sleep(nanoseconds: 50_000_000)
        gate.open(7)
        let woken = await waiting.value
        XCTAssertEqual(woken, 7)
        let late = await gate.value
        XCTAssertEqual(late, 7)
    }

    func testAThreadIsHeldUntilTheValueArrives() {
        let gate = Gate<Int>(), woken = expectation(description: "woken"), found = Locked(0)
        Thread.detachNewThread {
            let value = gate.wait()
            found.withLock { $0 = value }
            woken.fulfill()
        }
        Thread.sleep(forTimeInterval: 0.05)
        XCTAssertEqual(found.withLock { $0 }, 0)
        gate.open(7)
        wait(for: [woken], timeout: 10)
        XCTAssertEqual(found.withLock { $0 }, 7)
        XCTAssertEqual(gate.wait(), 7, "open already")
    }

    func testTheValueCanBeAskedForWithoutWaiting() {
        let gate = Gate<Int>()
        XCTAssertNil(gate.opened)
        gate.open(3)
        XCTAssertEqual(gate.opened, 3)
    }

    func testOnlyTheFirstOpenCounts() async {
        let gate = Gate<Int>()
        gate.open(1)
        gate.open(2)
        let value = await gate.value
        XCTAssertEqual(value, 1)
    }

    func testManyWaitersAllWake() async {
        let gate = Gate<String>()
        let waiters = (0..<20).map { _ in Task { await gate.value } }
        gate.open("tiles")
        for waiter in waiters {
            let value = await waiter.value
            XCTAssertEqual(value, "tiles")
        }
    }
}

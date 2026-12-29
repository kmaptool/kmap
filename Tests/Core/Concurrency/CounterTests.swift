import XCTest

@testable import kmap

final class CounterTests: XCTestCase {
    func testItCountsEveryIncrementFromEveryCore() {
        let counter = Counter()
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            for _ in 0..<1000 { counter.increment() }
        }
        XCTAssertEqual(counter.value, 8000)
    }

    func testItStartsAtZero() {
        XCTAssertEqual(Counter().value, 0)
    }

    func testEveryNumberIsTakenOnce() {
        let counter = Counter(), taken = Locked(Set<Int>())
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            for _ in 0..<100 {
                let number = counter.takeNext()
                taken.withLock { _ = $0.insert(number) }
            }
        }
        XCTAssertEqual(taken.withLock { $0 }, Set(0..<800))
        XCTAssertEqual(counter.incremented(), 801)
    }
}

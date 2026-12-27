import XCTest

@testable import kmap

final class MemoryBudgetTests: XCTestCase {
    func testWhatIsHeldAtOnceStaysWithinIt() async throws {
        let budget = MemoryBudget(bytes: 100), held = Locked((now: 0, most: 0, tasks: 0))
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<200 {
                group.addTask {
                    let bytes = [10, 35, 60, 100][index % 4]
                    await budget.holding(bytes) {
                        held.withLock {
                            $0.now += bytes
                            $0.most = max($0.most, $0.now)
                            $0.tasks += 1
                        }
                        Thread.sleep(forTimeInterval: 0.0002)
                        held.withLock { $0.now -= bytes }
                    }
                }
            }
        }
        let end = held.withLock { $0 }
        XCTAssertEqual(end.tasks, 200)
        XCTAssertEqual(end.now, 0)
        XCTAssertLessThanOrEqual(end.most, 100)
    }

    func testMoreThanThereIsRunsAlone() async {
        let budget = MemoryBudget(bytes: 100), running = Locked(0), most = Locked(0)
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<40 {
                group.addTask {
                    await budget.holding(index % 2 == 0 ? 1000 : 10) {
                        let now = running.withLock {
                            $0 += 1; return $0
                        }
                        if index % 2 == 0 { most.withLock { $0 = max($0, now) } }
                        Thread.sleep(forTimeInterval: 0.0002)
                        running.withLock { $0 -= 1 }
                    }
                }
            }
        }
        XCTAssertEqual(most.withLock { $0 }, 1)
    }

    /// Or a large request would wait for good. The 2 do not fit together.
    func testASmallRequestWaitsBehindALargeOne() async throws {
        let budget = MemoryBudget(bytes: 100), order = Locked<[Int]>([])
        await budget.holding(60) {
            for bytes in [80, 30] {
                Task {
                    await budget.holding(bytes) { order.withLock { $0.append(bytes) } }
                }
                // The next request comes after this one.
                Thread.sleep(forTimeInterval: 0.2)
            }
            XCTAssertEqual(order.withLock { $0 }, [], "40 bytes are free, and 80 wait")
        }
        try await eventually("both") { order.withLock { $0.count } == 2 }
        XCTAssertEqual(order.withLock { $0 }, [80, 30])
    }

    func testAThrowGivesTheBytesBack() async {
        struct Trouble: Error {}
        let budget = MemoryBudget(bytes: 100)
        for _ in 0..<3 { _ = try? await budget.holding(100) { throw Trouble() } }
        let answer = await budget.holding(100) { true }
        XCTAssertTrue(answer)
    }
}

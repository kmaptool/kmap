import XCTest

@testable import kmap

final class TaskLanesTests: XCTestCase {
    func testEveryIndexRunsOnceAndNoMoreLanesThanAsked() async throws {
        let seen = Locked([Int]()), running = Locked(0), most = Locked(0)
        try await TaskLanes.run(40, atOnce: 3) { index in
            let now = running.withLock { running -> Int in
                running += 1
                return running
            }
            most.withLock { $0 = max($0, now) }
            try await Task.sleep(nanoseconds: 1_000_000)
            seen.withLock { $0.append(index) }
            running.withLock { $0 -= 1 }
        }
        XCTAssertEqual(seen.withLock { $0.sorted() }, Array(0..<40))
        XCTAssertLessThanOrEqual(most.withLock { $0 }, 3)
    }

    func testNothingNewStartsAfterAThrow() async {
        let started = Counter()
        do {
            try await TaskLanes.run(100, atOnce: 2) { index in
                started.increment()
                if index == 0 { throw LaneRefusal() }
                try await Task.sleep(nanoseconds: 1_000_000_000)
            }
            XCTFail("the throw was lost")
        } catch {
            XCTAssertTrue(error is LaneRefusal, "\(error)")
        }
        XCTAssertLessThanOrEqual(started.value, 2)
    }

    func testNoLanesStillRunsAndNoWorkReturns() async throws {
        let ran = Counter()
        try await TaskLanes.run(2, atOnce: 0) { _ in ran.increment() }
        try await TaskLanes.run(0, atOnce: 4) { _ in ran.increment() }
        XCTAssertEqual(ran.value, 2)
    }

    /// The body may not look at the task.
    func testNothingNewStartsAfterAStop() async throws {
        let started = Counter(), first = Gate<Bool>(), stopped = Gate<Bool>()
        let run = Task {
            try await TaskLanes.run(50, atOnce: 1) { _ in
                started.increment()
                first.open(true)
                _ = await stopped.value
            }
        }
        try await eventually("the first lane") { first.opened != nil }
        run.cancel()
        stopped.open(true)
        switch try await settled(run, "the run") {
        case .success: XCTFail("the stop was lost")
        case .failure(let error): XCTAssertTrue(error is CancellationError, "\(error)")
        }
        XCTAssertEqual(started.value, 1)
    }
}

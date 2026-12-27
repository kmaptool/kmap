import XCTest

@testable import kmap

final class RequestLanesTests: XCTestCase {
    private let lanes = RequestLanes(atOnce: 2)
    private let url = URL(string: "http://a.test/x"), other = URL(string: "http://b.test/x")

    /// - Returns: a request under way until `mayEnd`.
    private func request(to url: URL?, _ begun: Counter, until mayEnd: Locked<Bool>) -> Task<Void, Error> {
        Task {
            try await lanes.run(to: url, timeout: 60) {
                begun.increment()
                while !mayEnd.withLock({ $0 }) { try await Task.sleep(nanoseconds: 1_000_000) }
            }
        }
    }

    func testTheRequestsPastTheLimitOfAServerWait() async throws {
        let mayEnd = Locked(false), begun = Counter(), begunThere = Counter()
        let here = (0..<5).map { _ in request(to: url, begun, until: mayEnd) }
        try await eventually("2 requests") { begun.value == 2 }
        let there = request(to: other, begunThere, until: mayEnd)
        try await eventually("a request to another server") { begunThere.value == 1 }
        XCTAssertEqual(begun.value, 2)
        mayEnd.withLock { $0 = true }
        for task in here + [there] { _ = try await settled(task, "the requests").get() }
        XCTAssertEqual(begun.value, 5)
    }

    func testAStopEndsTheWaitAndTakesNoPlace() async throws {
        let mayEnd = Locked(false), begun = Counter()
        let running = (0..<2).map { _ in request(to: url, begun, until: mayEnd) }
        try await eventually("2 requests") { begun.value == 2 }
        let stopped = request(to: url, begun, until: mayEnd), next = request(to: url, begun, until: mayEnd)
        stopped.cancel()
        let result = try await settled(stopped, "the stopped request", within: 5)
        XCTAssertThrowsError(try result.get()) { XCTAssertEqual(($0 as? URLError)?.code, .cancelled) }
        mayEnd.withLock { $0 = true }
        for task in running + [next] { _ = try await settled(task, "the requests").get() }
        XCTAssertEqual(begun.value, 3)
    }

    func testARequestThatFailsLeavesItsPlace() async throws {
        for _ in 0..<5 {
            do {
                try await lanes.run(to: url, timeout: 60) { throw URLError(.timedOut) }
                XCTFail("no error")
            } catch {
                XCTAssertEqual((error as? URLError)?.code, .timedOut)
            }
        }
        let begun = Counter()
        _ = try await settled(request(to: url, begun, until: Locked(true)), "a request").get()
        XCTAssertEqual(begun.value, 1)
    }

    /// 24 regions of a silent mirror would take 4 times as long as 6.
    func testAServerSilentForTheTimeoutIsNotWaitedFor() async throws {
        let mayEnd = Locked(false), begun = Counter()
        let running = (0..<2).map { _ in request(to: url, begun, until: mayEnd) }
        try await eventually("2 requests") { begun.value == 2 }
        let patient = request(to: url, begun, until: mayEnd)
        let short = Task { [lanes, url] in try await lanes.run(to: url, timeout: 0.3) { begun.increment() } }
        let result = try await settled(short, "the short wait", within: 20)
        XCTAssertThrowsError(try result.get()) { XCTAssertEqual(($0 as? URLError)?.code, .timedOut) }
        XCTAssertEqual(begun.value, 2)
        mayEnd.withLock { $0 = true }
        for task in running + [patient] { _ = try await settled(task, "the requests").get() }
        XCTAssertEqual(begun.value, 3)
    }

    /// A slow server is no silent one, and the end of another request by its time is no evidence on
    /// those that have just come.
    func testAnAnswerToAnotherPutsTheEndOfTheWaitOff() async throws {
        for (error, isServed) in [(nil, true), (URLError(.badServerResponse), true), (URLError(.timedOut), false)] {
            let lanes = RequestLanes(atOnce: 1), hasEnded = Locked(false)
            try await lanes.enter(url, timeout: 60)
            let waiting = (0..<20).map { _ in
                Task { [url] in
                    try await lanes.enter(url, timeout: 60)
                    try await Task.sleep(nanoseconds: 100_000_000)
                    lanes.leave(url, after: error)
                }
            }
            // After all those before it: 2 s.
            try await Task.sleep(nanoseconds: 200_000_000)
            let last = Task { [url] in
                defer { hasEnded.withLock { $0 = true } }
                try await lanes.run(to: url, timeout: 1) {}
            }
            try await Task.sleep(nanoseconds: 100_000_000)
            XCTAssertFalse(hasEnded.withLock { $0 })
            lanes.leave(url, after: error)
            let result = try await settled(last, "the last request")
            XCTAssertEqual((try? result.get()) != nil, isServed, "\(String(describing: error))")
            for task in waiting { _ = try await settled(task, "the others").get() }
        }
    }

    func testStopsAtAnyMomentLoseNoPlace() async throws {
        let ended = Counter()
        let run = Task { [lanes, url] in
            try await TaskLanes.run(400, atOnce: 16) { index in
                let task = Task {
                    try await lanes.run(to: url, timeout: 60) { try await Task.sleep(nanoseconds: 50_000) }
                }
                if index % 2 == 0 {
                    try await Task.sleep(nanoseconds: UInt64(index % 7) * 20_000)
                    task.cancel()
                }
                _ = await task.result
                ended.increment()
            }
        }
        try await settled(run, "the requests").get()
        XCTAssertEqual(ended.value, 400)
        let mayEnd = Locked(false), begun = Counter()
        let last = (0..<3).map { _ in request(to: url, begun, until: mayEnd) }
        try await eventually("2 requests") { begun.value == 2 }
        mayEnd.withLock { $0 = true }
        for task in last { _ = try await settled(task, "the requests").get() }
    }
}

private extension RequestLanes {
    func run(to url: URL?, timeout: TimeInterval, _ request: () async throws -> Void) async throws {
        try await enter(url, timeout: timeout)
        do {
            try await request()
            leave(url, after: nil)
        } catch {
            leave(url, after: error)
            throw error
        }
    }
}

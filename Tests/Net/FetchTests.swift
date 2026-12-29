#if !os(Windows)
import XCTest

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@testable import kmap

final class FetchTests: XCTestCase {
    /// On Linux a stop at the end of a request hung for good.
    func testAFetchStoppedAtAnyMomentEnds() async throws {
        let server = try LoopbackServer { .serving(Data(count: 100), to: $0) }
        addTeardownBlock { server.stop() }
        let ended = Counter()
        let run = Task {
            for round in 0..<600 {
                let fetch = Task { try await Fetch.data(server.url("/x")) }
                try await Task.sleep(nanoseconds: UInt64(round % 16) * 100_000)
                fetch.cancel()
                _ = await fetch.result
                ended.increment()
            }
        }
        _ = try await settled(run, "the stopped fetches").get()
        XCTAssertEqual(ended.value, 600)
    }

    /// Requests past its connections wait no longer than for an answer.
    func testTheTimesOfASilentServerDoNotAddUp() async throws {
        let atOnce = URLSession.shared.configuration.httpMaximumConnectionsPerHost
        let asked = Counter(), mayAnswer = Locked(false)
        let server = try LoopbackServer { request in
            asked.increment()
            while !mayAnswer.withLock({ $0 }) { usleep(10_000) }
            return .serving(Data(count: 1), to: request)
        }
        addTeardownBlock {
            mayAnswer.withLock { $0 = true }
            server.stop()
        }
        let fetches = (0..<5 * atOnce).map { _ in Task { try await Fetch.data(server.url("/x"), timeout: 3) } }
        for fetch in fetches {
            let result = try await settled(fetch, "a fetch")
            XCTAssertThrowsError(try result.get()) { XCTAssertTrue(NetworkFault.isOfNetwork($0, oneOf: [.timedOut])) }
        }
        XCTAssertLessThanOrEqual(asked.value, 2 * atOnce)
    }

    func testAStopDoesNotWaitForTheServer() async throws {
        let isAsked = Locked(false), mayAnswer = Locked(false)
        let server = try LoopbackServer { request in
            isAsked.withLock { $0 = true }
            while !mayAnswer.withLock({ $0 }) { usleep(10_000) }
            return .serving(Data(count: 100), to: request)
        }
        addTeardownBlock {
            mayAnswer.withLock { $0 = true }
            server.stop()
        }
        let fetch = Task { try await Fetch.data(server.url("/x")) }
        try await eventually("a request") { isAsked.withLock { $0 } }
        fetch.cancel()
        let result = try await settled(fetch, "the stopped fetch", within: 5)
        XCTAssertThrowsError(try result.get()) { XCTAssertEqual(($0 as? URLError)?.code, .cancelled) }
    }

    func testAStopBeforeTheRequestIsKept() async throws {
        let asked = Counter()
        let server = try LoopbackServer { request in
            asked.increment()
            return .serving(Data(count: 1), to: request)
        }
        addTeardownBlock { server.stop() }
        let ended = Counter(), answer = FetchAnswer { _ in ended.increment() },
            request = URLRequest(url: server.url("/x"))
        answer.stop()
        do {
            _ = try await withCheckedThrowingContinuation { answer.wait($0, for: request) }
            XCTFail("it was stopped")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .cancelled)
        }
        XCTAssertEqual(asked.value, 0)
        XCTAssertEqual(ended.value, 1)
    }

    /// The time of a request begins with its connection. The last ones wait here for longer than
    /// that.
    func testARequestThatWaitsForAConnectionHasAllItsTime() async throws {
        let server = try LoopbackServer { request in
            usleep(800_000)
            return .serving(Data(count: 1), to: request)
        }
        addTeardownBlock { server.stop() }
        let count = 3 * URLSession.shared.configuration.httpMaximumConnectionsPerHost, came = Counter()
        let run = Task {
            try await TaskLanes.run(count, atOnce: count) { index in
                _ = try await Fetch.data(server.url("/\(index)"), timeout: 1.5)
                came.increment()
            }
        }
        try await settled(run, "the requests").get()
        XCTAssertEqual(came.value, count)
    }

    func testTheBodyIsOfAnAnswerThatIsFine() async throws {
        let server = try LoopbackServer { request in
            request.path == "/x" ? .serving(Data("body".utf8), to: request) : .init(status: 404)
        }
        addTeardownBlock { server.stop() }
        let text = await Fetch.text(server.url("/x"))
        XCTAssertEqual(text, "body")
        do {
            _ = try await Fetch.data(server.url("/y"))
            XCTFail("there is none")
        } catch {
            guard case DownloadError.badStatus(404, _) = error else { return XCTFail("\(error)") }
        }
    }
}
#endif

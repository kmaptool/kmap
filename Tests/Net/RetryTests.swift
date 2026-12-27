import XCTest

@testable import kmap

/// The pauses and the tries of a request.
final class RetryTests: XCTestCase {
    /// A part may be refused for as long as the others receive.
    func testThePausesGrowToALimitAndStayThere() {
        XCTAssertEqual((1...5).map(Retry.pause), [2, 4, 8, 8, 8])
        for failures in [62, 63, 64, 200, Int.max] { XCTAssertEqual(Retry.pause(after: failures), 8) }
    }

    func testAProbeThatFailsOnceIsAskedAgainAndAnswers() async throws {
        // Of 3 HEADs at once the mirror may drop 1.
        var calls = 0
        var pauses: [Int] = []
        let answer = try await Retry.repeating(pause: { pauses.append($0) }) { () throws -> Int in
            calls += 1
            if calls < 3 { throw URLError(.timedOut) }
            return 42
        }
        XCTAssertEqual(answer, 42)
        XCTAssertEqual(calls, 3)
        XCTAssertEqual(pauses, [1, 2], "a growing pause between the tries")
    }

    func testAFinalAnswerIsNotAskedAgain() throws {
        let (calls, gaveUp) = try blocking { () async -> (Int, Bool) in
            var calls = 0
            do {
                _ = try await Retry.repeating(pause: { _ in }) { () throws -> Int in
                    calls += 1
                    throw DownloadError.badStatus(404)
                }
                return (calls, false)
            } catch {
                return (calls, true)
            }
        }
        XCTAssertTrue(gaveUp, "a 404 is final")
        XCTAssertEqual(calls, 1)
    }

    func testTheTriesRunOutAndTheLastErrorComesThrough() throws {
        let (calls, last) = try blocking { () async -> (Int, String) in
            var calls = 0
            do {
                _ = try await Retry.repeating(attempts: 2, pause: { _ in }) { () throws -> Int in
                    calls += 1
                    throw DownloadError.badStatus(503)
                }
                return (calls, "the tries did not run out")
            } catch {
                guard case DownloadError.badStatus(503) = error else { return (calls, "\(error)") }
                return (calls, "503")
            }
        }
        XCTAssertEqual(last, "503", "the last error comes through")
        XCTAssertEqual(calls, 3, "the first try and two more")
    }
}

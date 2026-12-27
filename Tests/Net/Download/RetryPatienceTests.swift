import XCTest

@testable import kmap

final class RetryPatienceTests: XCTestCase {
    private let url = URL(string: "http://a.test/x")!
    private let dropped = URLError(.networkConnectionLost), refused = DownloadError.badStatus(503)

    private let start = SuspendingClock.now, longest = Int(RetryPatience.longest.components.seconds)

    private var answering: ServerRecord {
        let server = ServerRecord()
        server.answerCame(from: url)
        return server
    }

    /// The next files of a build do not each wait for the same server.
    func testAServerWaitedForInVainIsGivenUpSoonByTheNext() {
        let server = answering
        var one = RetryPatience(with: server, of: url, at: after(0))
        var other = RetryPatience(with: server, of: url, at: after(200))
        XCTAssertFalse(one.goesOn(after: dropped, at: after(longest)))
        XCTAssertFalse(server.hasAnswered(url))
        for _ in 1...10 { XCTAssertTrue(other.goesOn(after: dropped, at: after(longest)), "it has its own time") }
        var next = RetryPatience(with: server, of: url, at: after(longest))
        for _ in 1...RetryPatience.triesBeforeAnswer {
            XCTAssertTrue(next.goesOn(after: dropped, at: after(longest)))
        }
        XCTAssertFalse(next.goesOn(after: dropped, at: after(longest)))
        next.bytesCame(at: after(longest))
        XCTAssertTrue(server.hasAnswered(url))
    }

    func testAServerThatAnswersToTheLastIsNotAway() {
        let server = answering
        var patience = RetryPatience(with: server, of: url, at: after(0))
        XCTAssertFalse(patience.goesOn(after: refused, at: after(longest)))
        XCTAssertTrue(server.hasAnswered(url))
    }

    func testAServerNeverHeardOfIsGivenUpSoon() throws {
        let server = ServerRecord()
        var patience = RetryPatience(with: server, of: url, at: after(0))
        server.answerCame(from: try XCTUnwrap(URL(string: "http://b.test/x")))
        for _ in 1...RetryPatience.triesBeforeAnswer { XCTAssertTrue(patience.goesOn(after: dropped, at: after(1))) }
        XCTAssertFalse(patience.goesOn(after: dropped, at: after(1)))
        // Another download from it had an answer.
        server.answerCame(from: try XCTUnwrap(URL(string: "http://a.test/y")))
        XCTAssertTrue(patience.goesOn(after: dropped, at: after(1)))
    }

    func testAnOutageOfMinutesIsWaitedOut() {
        var patience = RetryPatience(with: answering, of: url, at: after(1000))
        for second in stride(from: 1000, to: 1000 + longest, by: 5) {
            XCTAssertTrue(patience.goesOn(after: dropped, at: after(second)), "\(second)")
        }
        XCTAssertFalse(patience.goesOn(after: dropped, at: after(1000 + longest)))
    }

    /// It is not away. The failures between are of the network.
    func testAServerThatAnswersWithErrorsIsNotWaitedFor() {
        for most in [RetryPatience.tries, 3] {
            var patience = RetryPatience(with: answering, of: url, refusals: most, at: after(0))
            for _ in 1...most {
                XCTAssertTrue(patience.goesOn(after: refused, at: after(1)))
                XCTAssertTrue(patience.goesOn(after: dropped, at: after(1)))
            }
            XCTAssertFalse(patience.goesOn(after: refused, at: after(1)), "\(most)")
        }
    }

    func testAnErrorIsAnAnswerToo() {
        for (error, isAnswer) in [
            (refused, true), (DownloadError.badStatus(404), true), (DownloadError.rangesIgnored, true),
            (DownloadError.noContentLength, true), (dropped, false), (DownloadError.io("x"), false)
        ] as [(Error, Bool)] {
            let server = ServerRecord()
            var patience = RetryPatience(with: server, of: url, at: after(0))
            _ = patience.goesOn(after: error, at: after(1))
            XCTAssertEqual(server.hasAnswered(url), isAnswer, "\(error)")
        }
    }

    /// It takes a minute for each try.
    func testAServerThatHangsIsNotWaitedForLongerThanOneThatIsAway() {
        var patience = RetryPatience(with: answering, of: url, at: after(0))
        for index in 1...4 { XCTAssertTrue(patience.goesOn(after: dropped, at: after(index * 60))) }
        XCTAssertFalse(patience.goesOn(after: dropped, at: after(5 * 60)))
    }

    func testAFileThatStartsOverGetsItsTriesHoweverLongTheyTake() {
        let server = ServerRecord()
        var patience = RetryPatience(with: server, of: url, at: after(0))
        for index in 1...RetryPatience.tries {
            let now = after(index * 1000)
            patience.bytesWereLost(at: now)
            XCTAssertTrue(patience.goesOn(after: dropped, at: now), "\(index)")
        }
        XCTAssertTrue(server.hasAnswered(url))
        patience.bytesWereLost(at: after(9000))
        XCTAssertFalse(patience.goesOn(after: dropped, at: after(9000)))
    }

    /// It allows fewer connections than the file has parts.
    func testAServerThatServesTheOtherPartsIsWaitedFor() {
        for error: Error in [refused, dropped] {
            var patience = RetryPatience(with: answering, of: url, at: after(0))
            for index in 1...50 {
                let now = after(index * 60)
                patience.othersCame(at: now)
                XCTAssertTrue(patience.goesOn(after: error, at: now), "\(error) \(index)")
                XCTAssertEqual(patience.failures, index, "the pauses grow")
            }
            for _ in 1..<RetryPatience.tries { _ = patience.goesOn(after: error, at: after(3001)) }
            XCTAssertFalse(patience.goesOn(after: error, at: after(3000 + longest)))
        }
    }

    func testAByteBeginsItAnew() {
        let server = ServerRecord()
        var patience = RetryPatience(with: server, of: url, at: after(0))
        for _ in 0..<20 { _ = patience.goesOn(after: refused, at: after(1)) }
        patience.bytesCame(at: after(500))
        XCTAssertEqual(patience.failures, 0)
        XCTAssertTrue(server.hasAnswered(url))
        XCTAssertTrue(patience.goesOn(after: refused, at: after(499 + longest)))
    }

    private func after(_ seconds: Int) -> SuspendingClock.Instant { start + .seconds(seconds) }
}

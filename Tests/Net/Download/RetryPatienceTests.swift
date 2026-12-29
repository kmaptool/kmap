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

    /// The server is available. The failures between are of the network.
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

    /// Each try takes a minute.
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

    /// Otherwise each file of a build would take the time of 4 requests.
    func testATryThatHangsIsTheLastOfAServerGivenUp() {
        let server = answering
        server.wasGivenUp(url)
        server.answerCame(from: url)
        var hanging = RetryPatience(with: server, of: url, at: after(0))
        XCTAssertFalse(hanging.goesOn(after: dropped, at: after(60)))
        var quick = RetryPatience(with: server, of: url, at: after(0))
        for second in [0, 2, 6] { XCTAssertTrue(quick.goesOn(after: dropped, at: after(second))) }
        XCTAssertFalse(quick.goesOn(after: dropped, at: after(14)))
    }

    /// Only this file does not come.
    func testAServerThatSendsOtherFilesIsNotGivenUp() {
        let server = answering
        var patience = RetryPatience(with: server, of: url, at: after(0))
        for second in [180, 240] {
            XCTAssertTrue(patience.goesOn(after: dropped, at: after(second)))
            server.bytesCame(from: url, at: after(second + 10))
        }
        XCTAssertFalse(patience.goesOn(after: dropped, at: after(longest)))
        XCTAssertFalse(server.isGivenUp(url))
        XCTAssertTrue(server.isLost(only: url, by: dropped))
    }

    /// The try had begun before the end of the outage.
    func testATryAfterAnOutageDecidesWhetherTheFileIsLost() {
        for isSending in [true, false] {
            let server = answering
            var patience = RetryPatience(with: server, of: url, at: after(0))
            XCTAssertTrue(patience.goesOn(after: dropped, at: after(240)))
            server.bytesCame(from: url, at: after(250))
            XCTAssertTrue(patience.goesOn(after: dropped, at: after(longest)))
            XCTAssertFalse(server.isLost(only: url, by: dropped))
            if isSending { server.bytesCame(from: url, at: after(longest + 10)) }
            XCTAssertFalse(patience.goesOn(after: dropped, at: after(longest + 60)))
            XCTAssertEqual(server.isLost(only: url, by: dropped), isSending)
            XCTAssertEqual(server.isGivenUp(url), !isSending)
        }
    }

    /// Those at 5 are its own, and those at 7 of another file, so 1 more try decides.
    func testBytesOfTheFileItselfAreNoOtherFile() {
        let server = answering
        var patience = RetryPatience(with: server, of: url, at: after(0))
        XCTAssertTrue(patience.goesOn(after: dropped, at: after(1)))
        server.bytesCame(from: url, at: after(5))
        patience.bytesCame(at: after(5))
        XCTAssertTrue(patience.goesOn(after: dropped, at: after(6)))
        server.bytesCame(from: url, at: after(7))
        XCTAssertTrue(patience.goesOn(after: dropped, at: after(5 + longest)))
        XCTAssertFalse(server.isLost(only: url, by: dropped))
    }

    /// All the files stop, but not at the same moment.
    func testAnOutageIsNoFailureOfOneFile() {
        let server = answering
        server.bytesCame(from: url, at: after(0))
        var first = RetryPatience(with: server, of: url, at: after(0))
        server.bytesCame(from: url, at: after(1))
        for second in stride(from: 1, to: longest, by: 60) {
            XCTAssertTrue(first.goesOn(after: dropped, at: after(second)))
        }
        XCTAssertFalse(first.goesOn(after: dropped, at: after(longest)))
        XCTAssertTrue(server.isGivenUp(url))
    }

    func testThePauseThatTheServerAsksForIsKept() {
        var patience = RetryPatience(with: answering, of: url, at: after(0))
        XCTAssertTrue(patience.goesOn(after: DownloadError.badStatus(503, retryAfter: 60), at: after(1)))
        XCTAssertEqual(patience.pause, 60)
        XCTAssertTrue(patience.goesOn(after: DownloadError.badStatus(503, retryAfter: 1), at: after(61)))
        XCTAssertEqual(patience.pause, Retry.pause(after: 2), "no shorter than its own")
        XCTAssertTrue(patience.goesOn(after: dropped, at: after(62)))
        XCTAssertEqual(patience.pause, Retry.pause(after: 3))
    }

    /// The server may answer before that.
    func testAPauseLongerThanThePatienceDoesNotEndTheDownload() {
        var patience = RetryPatience(with: answering, of: url, at: after(0))
        XCTAssertTrue(patience.goesOn(after: DownloadError.badStatus(429, retryAfter: 3600), at: after(1)))
        XCTAssertEqual(patience.pause, Retry.pause(after: 1))
        XCTAssertTrue(patience.goesOn(after: DownloadError.badStatus(429, retryAfter: 100), at: after(longest - 100)))
        XCTAssertEqual(patience.pause, Retry.pause(after: 2))
        XCTAssertTrue(patience.goesOn(after: DownloadError.badStatus(429, retryAfter: .max), at: after(longest - 99)))
        XCTAssertTrue(patience.goesOn(after: DownloadError.badStatus(429, retryAfter: 90), at: after(longest - 98)))
        XCTAssertEqual(patience.pause, 90)
    }
}

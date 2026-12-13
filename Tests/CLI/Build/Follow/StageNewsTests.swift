import XCTest

@testable import kmap

final class StageNewsTests: XCTestCase {
    func testJSONReportsAStageOnlyForward() {
        XCTAssertEqual(StageNews.reported(.pending, after: nil, ended: false), .pending)
        XCTAssertEqual(StageNews.reported(.running, after: .pending, ended: false), .running)
        XCTAssertNil(StageNews.reported(.running, after: .running, ended: false), "said once")
        XCTAssertEqual(StageNews.reported(.done, after: .running, ended: false), .done)
        XCTAssertEqual(StageNews.reported(.failed, after: .running, ended: true), .failed)
        XCTAssertEqual(StageNews.reported(.skipped, after: .pending, ended: false), .skipped)
        // Not news to a reader.
        XCTAssertNil(StageNews.reported(.pending, after: .running, ended: false))
        XCTAssertNil(StageNews.reported(.pending, after: .pending, ended: true))
    }

    func testAStageHeldWhenTheBuildStoppedEndsFailedInJSON() {
        XCTAssertEqual(StageNews.reported(.pending, after: .running, ended: true), .failed)
    }

    func testAStageIsHeadedWhenItStartsAndAgainWhenItRunsAnew() {
        XCTAssertFalse(StageNews.heads(.pending, seen: nil, before: false))
        XCTAssertTrue(StageNews.heads(.running, seen: .pending, before: false))
        XCTAssertTrue(StageNews.heads(.done, seen: .pending, before: false), "began and ended between 2 polls")
        XCTAssertFalse(StageNews.heads(.running, seen: .running, before: true))
        XCTAssertFalse(StageNews.heads(.done, seen: .running, before: true))
        // As in a re-split.
        XCTAssertTrue(StageNews.heads(.running, seen: .done, before: true))
        XCTAssertTrue(StageNews.heads(.running, seen: .failed, before: true))
        // As while a damaged extract downloads again.
        XCTAssertTrue(StageNews.heads(.running, seen: .pending, before: true))
        // Updates switched off never ran.
        XCTAssertTrue(StageNews.heads(.skipped, seen: .pending, before: false, ran: true))
        XCTAssertFalse(StageNews.heads(.skipped, seen: .pending, before: false))
    }

    func testAStageSkippedOnceBegunIsToldWhenItEnded() {
        // Reported running, then skipped at its end.
        let start = Date(timeIntervalSince1970: 1000)
        var news = StageNews()
        let marks = news.marks(
            [stage(.download, .skipped, from: start, for: 0.2)],
            ended: false,
            stopped: "failed",
            polled: start.addingTimeInterval(1)
        )
        let told = marks.filter {
            if case .stage = $0.mark { return true }
            return false
        }
        XCTAssertEqual(told.map { Self.said($0.mark) }, ["download running", "download skipped"])
        XCTAssertEqual(told.map(\.at), [start, start.addingTimeInterval(0.2)])
    }

    func testAStageThatEndsAndOneThatBeginsBetween2PollsAreToldInTheirOrder() {
        // Both changes are read at once.
        let start = Date(timeIntervalSince1970: 1000)
        var news = StageNews()
        _ = news.marks(
            [stage(.preflight, .running, from: start)],
            ended: false,
            stopped: "failed",
            polled: start.addingTimeInterval(0.1)
        )
        let polled = start.addingTimeInterval(0.35)
        let marks = news.marks(
            [
                stage(.preflight, .done, from: start, for: 0.2),
                stage(.dataUpdate, .running, from: start.addingTimeInterval(0.25))
            ],
            ended: false,
            stopped: "failed",
            polled: polled
        )
        let lines = [
            LogEvent(text: "tools found", at: start.addingTimeInterval(0.15)),
            LogEvent(text: "checking data", at: start.addingTimeInterval(0.3))
        ]
        let said = LogPrinter.interleaved(lines, marks: marks).map(Self.said)
        XCTAssertEqual(
            said,
            [
                "tools found", "preflight done", "── \(StageID.dataUpdate.title)", "dataUpdate running",
                "checking data"
            ]
        )
    }

    func testAStageBegunAndEndedBetween2PollsIsToldRunningThenDone() {
        let start = Date(timeIntervalSince1970: 1000)
        var news = StageNews()
        let first = news.marks(
            [stage(.preflight, .pending, from: nil)],
            ended: false,
            stopped: "failed",
            polled: start
        )
        XCTAssertEqual(first.map { Self.said($0.mark) }, ["preflight pending"])
        let marks = news.marks(
            [stage(.preflight, .done, from: start.addingTimeInterval(0.05), for: 0.1)],
            ended: false,
            stopped: "failed",
            polled: start.addingTimeInterval(0.25)
        )
        let said = LogPrinter.interleaved([], marks: marks).map(Self.said)
        XCTAssertEqual(said.filter { $0.hasPrefix("preflight") }, ["preflight running", "preflight done"])
    }

    private static func said(_ item: LogPrinterItem) -> String {
        switch item {
        case .heading(let text): return text
        case .stage(let id, let status, _): return "\(id.rawValue) \(status.rawValue)"
        case .line(let line): return line.text
        }
    }

    private func stage(
        _ id: StageID,
        _ status: StageStatus,
        from started: Date?,
        for seconds: Double = 0
    ) -> BuildStage {
        var stage = BuildStage(id: id)
        stage.status = status
        stage.startedAt = started
        stage.seconds = seconds
        return stage
    }
}

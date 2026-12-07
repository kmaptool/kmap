import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class CLIOptionsTests: XCTestCase {
    func testTheSharedFlagsAreTakenOutOfTheArguments() {
        let (rest, options) = CLIOptions.take(from: ["regions", "--json", "austria"])
        XCTAssertEqual(rest, ["regions", "austria"])
        XCTAssertTrue(options.json)
        XCTAssertFalse(options.verbose)
    }

    func testACommandsOwnFlagsAreLeftAlone() {
        let (rest, _) = CLIOptions.take(from: [
            "build", "austria", "--parts=2",
            "--verbose"
        ])
        XCTAssertEqual(rest, ["build", "austria", "--parts=2"])
    }

    func testVerboseLowersWhatIsShown() {
        XCTAssertEqual(CLIOptions().showing, .info)
        XCTAssertEqual(CLIOptions(json: false, verbose: true).showing, .debug)
    }

    func testAnErrorIsReportedInTheWordsWrittenForIt() {
        XCTAssertEqual(CLIOutput.said(GeoTIFF.Trouble.notTIFF), "not a TIFF file")
        XCTAssertEqual(
            CLIOutput.said(ViewfinderTrouble.notCovered("N44E034")),
            "N44E034 is outside every Viewfinder zone"
        )
    }

    func testASystemErrorIsNotDumpedWithItsAddress() {
        let missing = URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString).pbf")
        do {
            _ = try Data(contentsOf: missing)
            XCTFail("the file does not exist")
        } catch {
            let said = CLIOutput.said(error)
            XCTAssertFalse(said.contains("0x"), said)
            XCTAssertFalse(said.contains("UserInfo"), said)
            XCTAssertFalse(said.isEmpty)
        }
    }

    func testANetworkOrPOSIXErrorIsReportedInItsWords() {
        let offline = CLIOutput.said(URLError(.notConnectedToInternet))
        XCTAssertFalse(offline.contains("URLError(") || offline.contains("_nsError"), offline)
        XCTAssertFalse(offline.contains("0x"), offline)
        XCTAssertFalse(offline.isEmpty)
        let missing = CLIOutput.said(POSIXError(.ENOENT))
        XCTAssertFalse(missing.contains("POSIXError("), missing)
        XCTAssertFalse(missing.isEmpty)
        // With no words written it still says its case.
        enum Broken: Error { case seam }
        XCTAssertEqual(CLIOutput.said(Broken.seam), "seam")
    }

    func testASystemErrorKeepsTheFileOrAddressItWasAbout() {
        let missing = CLIOutput.said(CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "/maps/x.osm.pbf"]))
        XCTAssertTrue(missing.contains("/maps/x.osm.pbf"), missing)
        XCTAssertFalse(missing.contains("UserInfo"), missing)
        let address = URL(string: "https://download.geofabrik.de/x.osm.pbf")!
        let offline = CLIOutput.said(
            URLError(.notConnectedToInternet, userInfo: [NSURLErrorFailingURLErrorKey: address])
        )
        XCTAssertTrue(offline.contains(address.absoluteString), offline)
        let named = CLIOutput.said(
            CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "x", NSLocalizedDescriptionKey: "x is gone"])
        )
        XCTAssertEqual(named, "x is gone")
    }

    func testAFileAddressIsNamedByItsPathAndADecodingErrorKeepsItsDetail() {
        let file = URL(fileURLWithPath: "/Users/Кирилл/maps/x.osm.pbf")
        let gone = CLIOutput.said(CocoaError(.fileNoSuchFile, userInfo: [NSURLErrorKey: file]))
        XCTAssertTrue(gone.contains("/Users/Кирилл/maps/x.osm.pbf"), gone)
        XCTAssertFalse(gone.contains("%D0"), gone)
        struct Settings: Decodable { let heap: Int }
        do {
            _ = try JSONDecoder().decode(Settings.self, from: Data(#"{"heap": "lots"}"#.utf8))
            XCTFail("not a number")
        } catch {
            XCTAssertTrue(CLIOutput.said(error).contains("heap"), CLIOutput.said(error))
        }
    }

    func testJSONReportsAStageOnlyForward() {
        XCTAssertEqual(CLI.reported(.pending, after: nil, ended: false), .pending)
        XCTAssertEqual(CLI.reported(.running, after: .pending, ended: false), .running)
        XCTAssertNil(CLI.reported(.running, after: .running, ended: false), "said once")
        XCTAssertEqual(CLI.reported(.done, after: .running, ended: false), .done)
        XCTAssertEqual(CLI.reported(.failed, after: .running, ended: true), .failed)
        XCTAssertEqual(CLI.reported(.skipped, after: .pending, ended: false), .skipped)
        // Not news to a reader.
        XCTAssertNil(CLI.reported(.pending, after: .running, ended: false))
        XCTAssertNil(CLI.reported(.pending, after: .pending, ended: true))
    }

    func testAStageHeldWhenTheBuildStoppedEndsFailedInJSON() {
        XCTAssertEqual(CLI.reported(.pending, after: .running, ended: true), .failed)
    }

    func testAStageIsHeadedWhenItStartsAndAgainWhenItRunsAnew() {
        XCTAssertFalse(CLI.heads(.pending, seen: nil, before: false))
        XCTAssertTrue(CLI.heads(.running, seen: .pending, before: false))
        XCTAssertTrue(CLI.heads(.done, seen: .pending, before: false), "began and ended between 2 polls")
        XCTAssertFalse(CLI.heads(.running, seen: .running, before: true))
        XCTAssertFalse(CLI.heads(.done, seen: .running, before: true))
        // As in a re-split.
        XCTAssertTrue(CLI.heads(.running, seen: .done, before: true))
        XCTAssertTrue(CLI.heads(.running, seen: .failed, before: true))
        // As while a damaged extract downloads again.
        XCTAssertTrue(CLI.heads(.running, seen: .pending, before: true))
        // Updates switched off never ran.
        XCTAssertTrue(CLI.heads(.skipped, seen: .pending, before: false, ran: true))
        XCTAssertFalse(CLI.heads(.skipped, seen: .pending, before: false))
    }

    func testTheLogKeepsPrintingOnceItsRingDropsTheOldestLines() {
        // 4000 in a build.
        let log = Log(limit: 3)
        var printer = CLI.LogPrinter()
        for n in 1...3 { log.append("line \(n)") }
        let first = CLILog.capture { printer.drain(log) }.out
        for n in 4...5 { log.append("line \(n)") }
        let second = CLILog.capture { printer.drain(log) }.out
        let third = CLILog.capture { printer.drain(log) }.out
        XCTAssertTrue(first.contains("line 1") && first.contains("line 3"), first)
        XCTAssertTrue(second.contains("line 4") && second.contains("line 5"), second)
        XCTAssertFalse(second.contains("line 3"), "printed once")
        XCTAssertEqual(third, "", "nothing new")
    }

    func testAHeadingStandsAboveTheLinesWrittenAfterItsStageBegan() {
        let start = Date(timeIntervalSince1970: 1000)
        func line(_ text: String, _ seconds: Double) -> LogEvent {
            LogEvent(text: text, at: start.addingTimeInterval(seconds))
        }
        let lines = [line("region", 0.1), line("cached", 1.2), line("elevation data", 1.5), line("compiled", 9)]
        let items = CLI.LogPrinter.interleaved(
            lines,
            marks: [
                (start.addingTimeInterval(8), .heading("── Compile map")),
                (start.addingTimeInterval(1), .heading("── Download OSM extract")),
                (start.addingTimeInterval(1.4), .heading("── Download elevation")),
                (start.addingTimeInterval(20), .heading("── Write output"))
            ]
        )
        let said = items.map(Self.said)
        XCTAssertEqual(
            said,
            [
                "region", "── Download OSM extract", "cached", "── Download elevation", "elevation data",
                "── Compile map", "compiled", "── Write output"
            ]
        )
    }

    func testHeadingsWithNoLinesStillPrint() {
        let items = CLI.LogPrinter.interleaved([], marks: [(Date(), .heading("── Split into tiles"))])
        XCTAssertEqual(items.count, 1)
    }

    func testAStageSkippedOnceBegunIsToldWhenItEnded() {
        // Told running, then skipped at its end.
        let start = Date(timeIntervalSince1970: 1000)
        var news = CLI.StageNews()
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
        var news = CLI.StageNews()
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
        let said = CLI.LogPrinter.interleaved(lines, marks: marks).map(Self.said)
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
        var news = CLI.StageNews()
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
        let said = CLI.LogPrinter.interleaved([], marks: marks).map(Self.said)
        XCTAssertEqual(said.filter { $0.hasPrefix("preflight") }, ["preflight running", "preflight done"])
    }

    func testALineWrittenAfterThePollWaitsForTheNext() {
        // Not by time: a clock may be set back.
        var printer = CLI.LogPrinter()
        let log = Log()
        log.send(LogEvent(text: "early", at: Date()))
        let last = log.lastSeq
        log.send(LogEvent(text: "late", at: Date().addingTimeInterval(-3600)))
        let first = CLILog.capture { printer.drain(log.snapshot(), through: last) }.out
        let second = CLILog.capture { printer.drain(log.snapshot(), through: log.lastSeq) }.out
        XCTAssertTrue(first.contains("early") && !first.contains("late"), first)
        XCTAssertTrue(second.contains("late") && !second.contains("early"), second)
    }

    private static func said(_ item: CLI.LogPrinter.Item) -> String {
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

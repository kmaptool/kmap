import XCTest

@testable import kmap

final class LogPrinterTests: XCTestCase {
    func testTheLogKeepsPrintingOnceItsRingDropsTheOldestLines() {
        // 4000 in a build.
        let log = Log(limit: 3)
        var printer = LogPrinter()
        for n in 1...3 { log.append("line \(n)") }
        let first = CLICapture.of { printer.drain(log) }.out
        for n in 4...5 { log.append("line \(n)") }
        let second = CLICapture.of { printer.drain(log) }.out
        let third = CLICapture.of { printer.drain(log) }.out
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
        let items = LogPrinter.interleaved(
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
        let items = LogPrinter.interleaved([], marks: [(Date(), .heading("── Split into tiles"))])
        XCTAssertEqual(items.count, 1)
    }

    func testALineWrittenAfterThePollWaitsForTheNext() {
        // Not by time: a clock may be set back.
        var printer = LogPrinter()
        let log = Log()
        log.send(LogEvent(text: "early", at: Date()))
        let last = log.lastSeq
        log.send(LogEvent(text: "late", at: Date().addingTimeInterval(-3600)))
        let first = CLICapture.of { printer.drain(log.snapshot(), through: last) }.out
        let second = CLICapture.of { printer.drain(log.snapshot(), through: log.lastSeq) }.out
        XCTAssertTrue(first.contains("early") && !first.contains("late"), first)
        XCTAssertTrue(second.contains("late") && !second.contains("early"), second)
    }

    func testALineIsMarkedByItsKindAndSeverity() {
        for (kind, severity, mark) in [
            (LogKind.step, LogSeverity.info, "> "), (.ok, .info, "\(Glyph.drawable("✓")) "),
            (.plain, .warn, "! "), (.output, .error, "\(Glyph.drawable("✕")) "), (.plain, .info, "  "),
            (.output, .debug, "  ")
        ] {
            XCTAssertEqual(LogPrinter.prefix(LogEvent(text: "", severity: severity, kind: kind)), mark)
        }
    }

    private static func said(_ item: LogPrinterItem) -> String {
        switch item {
        case .heading(let text): return text
        case .stage(let id, let status, _): return "\(id.rawValue) \(status.rawValue)"
        case .line(let line): return line.text
        }
    }

    func testAQuietLogIsPrintedOnlyWhereAsked() {
        let log = Log()
        log.append("detail")
        defer { CLIOutput.begin(CLIOptions(), command: "test") }
        CLIOutput.begin(CLIOptions(), command: "test")
        XCTAssertEqual(CLICapture.of { LogPrinter.printIfVerbose(log) }.out, "")
        CLIOutput.begin(CLIOptions(verbose: true), command: "test")
        XCTAssertEqual(CLICapture.of { LogPrinter.printIfVerbose(log) }.out, "  detail\n")
    }
}

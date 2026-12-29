import XCTest

@testable import kmap

/// The log of a run, for the build screen, the file and other sinks.
final class LogTests: XCTestCase {
    private final class Relay: LogSink {
        private let body: (LogEvent) -> Void

        init(_ body: @escaping (LogEvent) -> Void) { self.body = body }

        func receive(_ event: LogEvent) { body(event) }
    }

    func testLinesComeBackInTheOrderTheyWereWritten() {
        let log = Log()
        log.step("splitting")
        log.ok("7 tiles")
        log.warn("a tile was dense")
        log.error("mkgmap failed")
        let lines = log.snapshot()
        XCTAssertEqual(
            lines.map(\.text),
            [
                "splitting", "7 tiles", "a tile was dense",
                "mkgmap failed"
            ]
        )
        XCTAssertEqual(lines.map(\.kind), [.step, .ok, .plain, .plain])
        XCTAssertEqual(lines.map(\.severity), [.info, .info, .warn, .error])
        XCTAssertEqual(log.count, 4)
    }

    func testEveryEventIsNumberedSoAReaderCanTellItMissedOne() {
        let log = Log()
        for i in 0..<5 { log.append("line \(i)") }
        XCTAssertEqual(log.snapshot().map(\.seq), [1, 2, 3, 4, 5])
    }

    func testWhatIsDroppedAtTheDoorIsNotNumberedEither() {
        // Only the events that a sink takes are numbered.
        let log = Log()
        log.append("kept")
        log.debug("dropped")
        log.append("kept too")
        XCTAssertEqual(log.snapshot().map(\.seq), [1, 2])
    }

    func testDetailIsOffUntilItIsAskedFor() {
        let log = Log()
        log.debug("mkgmap --route --index")
        log.output("SEVERE (StyleImpl): line 12")
        XCTAssertEqual(log.count, 0)

        log.showing = .debug
        log.debug("mkgmap --route --index")
        XCTAssertEqual(log.snapshot().map(\.text), ["mkgmap --route --index"])
    }

    func testRaisingTheFloorLeavesWhatWasAlreadySaid() {
        let log = Log()
        log.append("said before")
        log.showing = .error
        log.append("said after")
        XCTAssertEqual(log.snapshot().map(\.text), ["said before"])
    }

    func testAnEventCarriesTheFactsAsWellAsTheSentence() {
        // The tile count without parsing the text.
        let log = Log()
        log.ok("7 tile(s)", stage: "split", fields: ["tiles": 7])
        let event = log.snapshot()[0]
        XCTAssertEqual(event.stage, "split")
        XCTAssertEqual(event.fields["tiles"], .int(7))
    }

    func testAnEmptyLineIsNotKept() {
        // Blank lines would push real ones out of the buffer.
        let log = Log()
        log.append("")
        log.append("\n")
        log.append("\r\n")
        XCTAssertEqual(log.count, 0)
    }

    func testTerminalEscapesAreStrippedRatherThanPaintedIntoTheLog() {
        // A tool with a progress bar of its own would repaint the screen.
        let log = Log()
        log.append("\u{1B}[32mdone\u{1B}[0m")
        log.append("\u{1B}]0;a title\u{07}building")
        XCTAssertEqual(log.snapshot().map(\.text), ["done", "building"])
    }

    func testTheBufferStopsGrowingAndKeepsTheNewestLines() {
        let log = Log(limit: 10)
        for i in 0..<100 { log.append("line \(i)") }
        XCTAssertEqual(log.count, 10)
        XCTAssertEqual(log.snapshot().first?.text, "line 90")
        XCTAssertEqual(log.snapshot().last?.text, "line 99")
    }

    func testItIsWrittenToFromEveryCoreAtOnceWithoutLosingALine() {
        let log = Log(limit: 100_000)
        DispatchQueue.concurrentPerform(iterations: 8) { worker in
            for i in 0..<500 { log.append("worker \(worker) line \(i)") }
        }
        XCTAssertEqual(log.count, 4000)
    }

    func testAnAttachedSinkSeesEveryEventTheRingDoes() {
        let log = Log()
        let seen = LogRing()
        log.attach(seen, showing: .info)
        log.step("one")
        log.warn("two")
        XCTAssertEqual(seen.snapshot().map(\.text), log.snapshot().map(\.text))
    }

    func testASinkCanAskForDetailTheInterfaceIsNotShowing() {
        // The screen stays readable, and the file has what the tools printed.
        let log = Log(showing: .info)
        let record = LogRing()
        log.attach(record, showing: .debug)
        log.append("compiling")
        log.output("SEVERE (StyleImpl): line 12")
        XCTAssertEqual(log.snapshot().map(\.text), ["compiling"])
        XCTAssertEqual(
            record.snapshot().map(\.text),
            ["compiling", "SEVERE (StyleImpl): line 12"]
        )
    }

    func testTheNumberingCountsWhatWasMadeNotWhatEachSinkSaw() {
        // A gap in the numbers of a reader is a line for another one, not a loss.
        let log = Log(showing: .info)
        let record = LogRing()
        log.attach(record, showing: .debug)
        log.append("one")
        log.debug("detail")
        log.append("two")
        XCTAssertEqual(log.snapshot().map(\.seq), [1, 3])
        XCTAssertEqual(record.snapshot().map(\.seq), [1, 2, 3])
    }

    func testTheMirrorFileKeepsTheDetailTheScreenLeavesOut() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-log-\(UUID().uuidString)/build.log")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        do {
            let log = Log(mirrorTo: url, showing: .info)
            log.step("compiling")
            log.output("mkgmap: reading style")
        }
        XCTAssertEqual(
            try String(contentsOf: url, encoding: .utf8),
            "compiling\nmkgmap: reading style\n"
        )
    }

    /// Otherwise the second would empty the log of the first.
    func testRunsOfTheSameSecondHaveLogsOfTheirOwn() throws {
        let folder = try scratchFolder().appendingPathComponent("logs")
        let names = Locked<[String]>([])
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            let name = LogFile.new("map-7", in: folder)?.lastPathComponent ?? "none"
            names.withLock { $0.append(name) }
        }
        XCTAssertEqual(
            Set(names.withLock { $0 }),
            Set(["map-7.log"] + (2...8).map { "map-7-\($0).log" })
        )
        let file = folder.appendingPathComponent("file")
        try FileTools.write("", to: file)
        XCTAssertNil(LogFile.new("a", in: file.appendingPathComponent("logs")))
    }

    func testTheMirrorFileHoldsTheSameLines() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-log-\(UUID().uuidString)/build.log")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        do {
            let log = Log(mirrorTo: url)
            log.step("one")
            log.append("\u{1B}[1mtwo\u{1B}[0m")
        }  // flushed and closed on leaving scope
        let written = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(written, "one\ntwo\n")
    }

    func testTheRingHoldsEventsInTheOrderOfTheirNumbers() {
        // Readers go by number: an event put in the ring after a later one would be skipped or
        // printed twice.
        let log = Log(limit: 100_000)
        DispatchQueue.concurrentPerform(iterations: 8) { lane in
            for n in 0..<2_000 { log.append("lane \(lane) line \(n)") }
        }
        let numbers = log.snapshot().map(\.seq)
        XCTAssertEqual(numbers.count, 16_000)
        XCTAssertEqual(numbers, numbers.sorted())
        XCTAssertEqual(Set(numbers).count, numbers.count)
    }

    func testAFullRingKeepsTheLastEventsOldestFirst() {
        let log = Log(limit: 3)
        for n in 1...7 { log.append("line \(n)") }
        XCTAssertEqual(log.snapshot().map(\.text), ["line 5", "line 6", "line 7"])
        XCTAssertEqual(log.snapshot().map(\.seq), [5, 6, 7])
        XCTAssertEqual(log.count, 3)
        log.append("line 8")
        XCTAssertEqual(log.snapshot().map(\.text), ["line 6", "line 7", "line 8"])
    }

    /// Of many threads, and with a sink that is slow now and then.
    func testASinkGetsTheEventsInTheOrderOfTheirNumbers() {
        let log = Log(), got = Locked<[Int]>([])
        log.attach(
            Relay { event in
                if event.seq % 7 == 0 { Thread.sleep(forTimeInterval: 0.0001) }
                got.withLock { $0.append(event.seq) }
            },
            showing: .info
        )
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            for number in 0..<200 { number % 5 == 0 ? log.debug("d") : log.append("x") }
        }
        XCTAssertEqual(got.withLock { $0 }, Array(1...1280))
    }

    /// A log file may be on a disk that hangs.
    func testASlowSinkHoldsUpOnlyTheThreadsThatWrite() async throws {
        let log = Log(), isWriting = Locked(false), mayEnd = Locked(false)
        log.attach(
            Relay { _ in
                isWriting.withLock { $0 = true }
                while !mayEnd.withLock({ $0 }) { Thread.sleep(forTimeInterval: 0.001) }
            }
        )
        for _ in 1...2 { Thread.detachNewThread { log.append("x") } }
        try await eventually("both events", within: 10) { log.count == 2 && isWriting.withLock { $0 } }
        let seen = Locked<Int?>(nil)
        Thread.detachNewThread {
            let last = log.lastSeq
            seen.withLock { $0 = last }
        }
        defer { mayEnd.withLock { $0 = true } }
        try await eventually("the number of the last event", within: 10) { seen.withLock { $0 } == 2 }
    }
}

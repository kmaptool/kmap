import XCTest

@testable import kmap

final class ProcessProbeTests: XCTestCase {
    func testCaptureReturnsWhatTheToolPrinted() {
        let echo = TestShell.echo("mkgmap 4917")
        let out = ProcessProbe.capture(echo.executable, echo.arguments)
        XCTAssertEqual(out?.trimmingCharacters(in: .whitespacesAndNewlines), "mkgmap 4917")
    }

    func testCaptureAnswersNothingForSomethingThatIsNotAToolAtAll() {
        XCTAssertNil(ProcessProbe.capture(TestShell.nowhere, ["-version"]))
        XCTAssertNil(ProcessProbe.capture(NSTemporaryDirectory(), ["-version"]))
    }

    func testOutputLeavesTheErrorStreamOut() {
        let out = ProcessProbe.output(TestShell.path, TestShell.arguments(.toBothStreams))
        XCTAssertEqual(out?.trimmingCharacters(in: .whitespacesAndNewlines), "out")
    }

    func testOutputIsNothingWhereTheToolFailed() {
        XCTAssertNil(ProcessProbe.output(TestShell.path, TestShell.arguments(.failWithReason)))
        XCTAssertNil(ProcessProbe.output(TestShell.path, TestShell.arguments(.exitSeven)))
    }

    func testCaptureGivesUpOnSomethingThatNeverFinishes() {
        let started = Date()
        _ = ProcessProbe.capture(TestShell.path, TestShell.arguments(.sleep), timeout: 1)
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    #if !os(Windows)
    /// Though it ignores SIGTERM.
    func testAProbeLeavesNoToolBehind() throws {
        let file = try scratchFolder().appendingPathComponent("pid")
        let script = "echo $$ > '\(file.path)'; trap '' TERM; while :; do sleep 0.1; done"
        XCTAssertNil(ProcessProbe.exitCode("/bin/sh", ["-c", script], timeout: 0.5))
        let pid = try XCTUnwrap(
            pid_t(String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))
        )
        XCTAssertNotEqual(kill(pid, 0), 0)
    }
    #endif

    #if !os(Windows)
    /// The tool ends when asked, and what it started does not.
    func testAProbeLeavesNoChildOfTheToolBehind() throws {
        let file = try scratchFolder().appendingPathComponent("pid")
        let script = "(trap '' TERM; exec sleep 60) & echo $! > '\(file.path)'; wait"
        XCTAssertNil(ProcessProbe.output("/bin/sh", ["-c", script], timeout: 0.5))
        let pid = try XCTUnwrap(
            pid_t(String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))
        )
        // Until the system collects it.
        let deadline = Date().addingTimeInterval(10)
        while kill(pid, 0) == 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        XCTAssertNotEqual(kill(pid, 0), 0)
    }
    #endif

    func testOutputIsNothingAtTheTimeout() {
        XCTAssertNil(ProcessProbe.output(TestShell.path, TestShell.arguments(.sleep), timeout: 0.5))
    }
}

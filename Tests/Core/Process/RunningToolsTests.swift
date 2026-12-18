import XCTest

@testable import kmap

#if !os(Windows)
final class RunningToolsTests: XCTestCase {
    func testEveryTrackedToolIsStopped() throws {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/bin/sleep")
        tool.arguments = ["30"]
        try tool.run()
        RunningTools.shared.track(tool)
        defer { RunningTools.shared.untrack(tool) }
        XCTAssertTrue(tool.isRunning)
        RunningTools.shared.stopAll()
        XCTAssertTrue(ProcessSignal.waitForExit(tool, within: 2))
    }

    func testWhatAToolForkedIsStoppedWithIt() throws {
        let file = scratchFile()
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/bin/sh")
        tool.arguments = ["-c", "sleep 30 & echo $! > '\(file.path)'; wait"]
        try tool.run()
        RunningTools.shared.track(tool)
        defer { RunningTools.shared.untrack(tool) }
        let worker = try XCTUnwrap(pid(in: file))

        RunningTools.shared.stopAll(grace: 1)

        XCTAssertTrue(ProcessSignal.waitForExit(tool, within: 2))
        XCTAssertTrue(isGone(worker, within: 2), "the forked worker")
    }

    /// What it forked finishes, as dpkg under apt must.
    func testAToolTrackedAloneKeepsItsGroupWhenItEndsInTheGrace() throws {
        let file = scratchFile()
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/bin/sh")
        tool.arguments = ["-c", "trap 'exit 0' TERM; sleep 30 & echo $! > '\(file.path)'; wait"]
        // As the runner does.
        #if !os(Linux)
        let untracked = expectation(description: "untracked")
        #endif
        tool.terminationHandler = { ended in
            RunningTools.shared.untrack(ended)
            #if !os(Linux)
            untracked.fulfill()
            #endif
        }
        try tool.run()
        RunningTools.shared.track(tool, alone: true)
        let worker = try XCTUnwrap(pid(in: file))
        defer { kill(worker, SIGKILL) }

        RunningTools.shared.stopAll(grace: 1.5)
        #if os(Linux)
        // Foundation hears of the end by a socket the worker holds too.
        XCTAssertTrue(isGone(tool.processIdentifier, within: 2), "the tool")
        #else
        wait(for: [untracked], timeout: 2)
        XCTAssertFalse(tool.isRunning)
        #endif
        XCTAssertFalse(isGone(worker, within: 0.3), "the worker it forked")
    }

    /// The program may end in the grace of a cancelled tool.
    func testACancelledToolStaysTrackedUntilItIsKilled() async throws {
        let file = scratchFile()
        let runner = ProcessRunner()
        let run = Task {
            try? await runner.run("/bin/sh", ["-c", "trap '' TERM; echo $$ > '\(file.path)'; sleep 30"]) { _ in }
        }
        let tool = try XCTUnwrap(pid(in: file))
        runner.cancel()
        // The run waits for it.
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(kill(tool, 0), 0, "it ignores the ask")

        RunningTools.shared.stopAll(grace: 0)

        XCTAssertTrue(isGone(tool, within: 1.5), "killed on the way out, before the runner's own grace")
        _ = await run.value
    }

    /// The program may end before the runner's own grace.
    func testWhatAnEndedCancelledToolLeftInItsGroupIsKilledOnTheWayOut() async throws {
        let file = scratchFile()
        let tools = RunningTools()
        let runner = ProcessRunner(tools: tools)
        let ended = scratchFile()
        let script = """
            trap 'touch "\(ended.path)"; exit 0' TERM
            (trap '' TERM; exec sleep 30) &
            echo $! > '\(file.path)'
            while :; do sleep 0.1; done
            """
        let done = Locked(false)
        let run = Task {
            _ = try? await runner.run("/bin/sh", ["-c", script]) { _ in }
            done.withLock { $0 = true }
        }
        let left = try XCTUnwrap(pid(in: file))
        defer { kill(left, SIGKILL) }
        runner.cancel()
        try await eventually("the end of the tool") { FileTools.exists(ended) }
        // On Linux Foundation hears of the end only once what it left has gone too.
        _ = await settles(within: 1) { done.withLock { $0 } }
        XCTAssertEqual(kill(left, 0), 0, "it ignores the ask")

        tools.stopAll(grace: 0)

        XCTAssertTrue(isGone(left, within: 1.5))
        _ = await run.value
    }

    /// 3 s after the request.
    func testACancelledToolThatDoesNotEndIsKilled() async throws {
        let file = scratchFile()
        let runner = ProcessRunner()
        let run = Task {
            try? await runner.run("/bin/sh", ["-c", "trap '' TERM; echo $$ > '\(file.path)'; sleep 30"]) { _ in }
        }
        let tool = try XCTUnwrap(pid(in: file))
        runner.cancel()
        _ = await run.value
        XCTAssertTrue(isGone(tool, within: 5))
    }

    func testOnceLeavingNoToolStartsAndALateOneIsKilled() async throws {
        let tools = RunningTools()
        tools.leave(grace: 0)
        let file = scratchFile()
        do {
            _ = try await ProcessRunner(tools: tools).run("/bin/sh", ["-c", "touch '\(file.path)'"]) { _ in }
            XCTFail("a tool started while leaving")
        } catch ProcessRunError.cancelled {}
        XCTAssertFalse(FileTools.exists(file))
        XCTAssertNil(ProcessProbe.exitCode("/bin/sh", ["-c", "true"], tools: tools), "a probe neither")

        let late = Process()
        late.executableURL = URL(fileURLWithPath: "/bin/sleep")
        late.arguments = ["30"]
        try late.run()
        tools.track(late)
        defer { tools.untrack(late) }
        XCTAssertTrue(ProcessSignal.waitForExit(late, within: 2))
    }

    /// As a screen does: it cancels the task, which cancels the runner, and the runner itself.
    func testACancelMadeTwiceLeavesWhatAToolAloneForked() async throws {
        let (worker, runner) = (scratchFile(), ProcessRunner())
        let script = "sleep 30 & echo $! > '\(worker.path)'; wait"
        let run = Task { try? await runner.run("/bin/sh", ["-c", script], alone: true) { _ in } }
        let forked = try XCTUnwrap(pid(in: worker))
        defer { kill(forked, SIGKILL) }
        runner.cancel()
        runner.cancel()
        _ = await run.value
        XCTAssertFalse(isGone(forked, within: 4), "past the grace of 3 s")
    }

    private func scratchFile() -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pid-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        return file
    }

    /// Once the script has written it.
    private func pid(in file: URL) -> pid_t? {
        for _ in 0..<250 {
            if let text = try? String(contentsOf: file, encoding: .utf8), text.hasSuffix("\n"),
                let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines))
            {
                return pid
            }
            usleep(20_000)
        }
        return nil
    }

    /// Or a zombie, which `kill(pid, 0)` still finds: a container may reap late.
    private func isGone(_ pid: pid_t, within seconds: Double) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if kill(pid, 0) != 0 { return true }
            #if os(Linux)
            if let stat = try? String(contentsOfFile: "/proc/\(pid)/stat", encoding: .utf8),
                let close = stat.lastIndex(of: ")"),
                stat[stat.index(after: close)...].trimmingCharacters(in: .whitespaces).hasPrefix("Z")
            {
                return true
            }
            #endif
            usleep(20_000)
        }
        return false
    }
}
#endif

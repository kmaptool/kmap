import XCTest

@testable import kmap

final class ProcessRunnerTests: XCTestCase {
    func testOutputArrivesLineByLineAndTheExitCodeIsReported() async throws {
        let (result, lines) = try await collect(TestShell.path, TestShell.arguments(.twoLines))
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(lines, ["one", "two"])
    }

    /// A build reads what the last lines meant as soon as the tool is gone.
    func testEveryLineIsDeliveredBeforeTheRunReturns() async throws {
        for _ in 0..<10 {
            let seen = Locked(0)
            _ = try await ProcessRunner().run(TestShell.path, TestShell.arguments(.twoLines)) { _ in
                Thread.sleep(forTimeInterval: 0.03)
                seen.withLock { $0 += 1 }
            }
            XCTAssertEqual(seen.withLock { $0 }, 2)
        }
    }

    func testWhatIsPrintedWithoutATrailingNewlineIsNotLost() async throws {
        // As the last one often is.
        let (_, lines) = try await collect(TestShell.path, TestShell.arguments(.withoutTrailingNewline))
        XCTAssertEqual(lines, ["no newline here"])
    }

    func testLinesEndedTheWindowsWayAreStillLines() async throws {
        // Swift counts "\r\n" as 1 Character.
        let (_, lines) = try await collect(
            TestShell.path,
            TestShell.arguments(.twoLinesWithCarriageReturns)
        )
        XCTAssertEqual(lines, ["one", "two"])
    }

    func testStandardErrorIsGatheredWithStandardOutput() async throws {
        // Java writes its failures there.
        let (_, lines) = try await collect(TestShell.path, TestShell.arguments(.toBothStreams))
        XCTAssertEqual(Set(lines), ["out", "err"])
    }

    func testANonZeroExitIsThrownWithTheLastLinesForContext() async throws {
        do {
            _ = try await collect(TestShell.path, TestShell.arguments(.failWithReason))
            XCTFail("a failing command came back as success")
        } catch let error as ProcessRunError {
            guard case .failed(_, let code, let tail) = error else {
                return XCTFail("wrong error: \(error)")
            }
            XCTAssertEqual(code, 3)
            XCTAssertTrue(tail.contains("the reason"), "\(tail)")
            XCTAssertTrue(error.errorDescription?.contains("3") ?? false)
            XCTAssertTrue(error.errorDescription?.contains("the reason") ?? false)
        }
    }

    func testAFailureCanBeAllowedWhenTheCallerMeansToReadTheCode() async throws {
        let (result, _) = try await collect(TestShell.path, TestShell.arguments(.exitSeven), allowFailure: true)
        XCTAssertEqual(result.exitCode, 7)
    }

    func testSomethingThatIsNotThereFailsToLaunchRatherThanHanging() async {
        do {
            _ = try await collect(TestShell.nowhere, [])
            XCTFail("launched something that does not exist")
        } catch let error as ProcessRunError {
            guard case .launchFailed = error else { return XCTFail("wrong error: \(error)") }
        } catch {
            XCTFail("wrong error: \(error)")
        }
    }

    func testTheEnvironmentIsAddedToTheOneKmapHasRatherThanReplacingIt() async throws {
        // Java needs PATH and HOME.
        let (_, lines) = try await collect(
            TestShell.path,
            TestShell.arguments(.reportEnvironment)
        )
        XCTAssertEqual(lines.first, "unset")

        let lock = NSLock()
        var withEnv: [String] = []
        _ = try await ProcessRunner().run(
            TestShell.path,
            TestShell.arguments(.reportEnvironment),
            environment: ["KMAP_TEST_VALUE": "here"]
        ) { line in
            lock.lock(); withEnv.append(line); lock.unlock()
        }
        XCTAssertEqual(withEnv, ["here", "path-is-set"])
    }

    func testTheWorkingDirectoryIsWhereTheCallerSaysItIs() async throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-cwd-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let lock = NSLock()
        var lines: [String] = []
        _ = try await ProcessRunner().run(
            TestShell.path,
            TestShell.arguments(.printWorkingDirectory),
            cwd: directory
        ) { line in
            lock.lock(); lines.append(line); lock.unlock()
        }
        // /tmp is a link here.
        XCTAssertEqual(
            lines.first.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path },
            directory.resolvingSymlinksInPath().path
        )
    }

    func testAChildDoesNotInheritTheTerminal() async throws {
        // Or a tool that asks something swallows keystrokes and waits.
        let (_, lines) = try await collect(TestShell.path, TestShell.arguments(.echoWhatWasTyped))
        XCTAssertEqual(lines, ["got:"])
    }

    func testCancellingStopsALongCommand() async throws {
        let runner = ProcessRunner()
        let started = Date()
        Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            runner.cancel()
        }
        do {
            _ = try await runner.run(TestShell.path, TestShell.arguments(.sleep)) { _ in }
            XCTFail("the command was not stopped")
        } catch let error as ProcessRunError {
            guard case .cancelled = error else { return XCTFail("wrong error: \(error)") }
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }

    private func collect(
        _ executable: String,
        _ arguments: [String],
        allowFailure: Bool = false
    ) async throws -> (result: ProcessRunner.Result, lines: [String]) {
        let lock = NSLock()
        var lines: [String] = []
        let result = try await ProcessRunner().run(
            executable,
            arguments,
            allowFailure: allowFailure
        ) { line in
            lock.lock(); lines.append(line); lock.unlock()
        }
        return (result, lines)
    }
}

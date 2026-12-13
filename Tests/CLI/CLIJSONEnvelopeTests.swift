import XCTest

@testable import kmap

/// 1 object a line, `start` first, `end` last, `seq` without gaps, and a failure explained.
final class CLIJSONEnvelopeTests: XCTestCase {
    private typealias Run = (code: Int32, events: [[String: Any]], error: String)

    override func tearDown() {
        CLILog.proseSuppressed = false
        super.tearDown()
    }

    private func run(_ arguments: [String]) async throws -> Run {
        var code: Int32 = 0
        let previous = CLILog.proseSuppressed
        defer { CLILog.proseSuppressed = previous }
        let collected = await CLICapture.awaiting {
            code = await CLI.run(arguments)
        }
        let events = try collected.out.split(separator: "\n").filter { !$0.isEmpty }
            .map { line -> [String: Any] in
                let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
                return try XCTUnwrap(object as? [String: Any], String(line))
            }
        return (code, events, collected.error)
    }

    private func assertEnvelope(
        _ run: Run,
        command: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(run.error, "", "stderr must stay empty under --json", file: file, line: line)
        guard let first = run.events.first, let last = run.events.last else {
            XCTFail("no events at all", file: file, line: line); return
        }
        XCTAssertEqual(first["event"] as? String, "start", file: file, line: line)
        XCTAssertEqual(first["command"] as? String, command, file: file, line: line)
        XCTAssertNotNil(first["schema"], file: file, line: line)
        XCTAssertNotNil(first["version"], file: file, line: line)
        XCTAssertEqual(last["event"] as? String, "end", file: file, line: line)
        XCTAssertEqual(last["code"] as? Int, Int(run.code), file: file, line: line)
        XCTAssertEqual(last["ok"] as? Bool, run.code == 0, file: file, line: line)
        let seqs = run.events.map { $0["seq"] as? Int }
        XCTAssertEqual(
            seqs,
            (1...run.events.count).map { $0 },
            "seq must count from 1 without gaps",
            file: file,
            line: line
        )
        for event in run.events {
            XCTAssertNotNil(event["at"], "every line carries a timestamp", file: file, line: line)
        }
        let names = run.events.compactMap { $0["event"] as? String }
        if run.code != 0 {
            XCTAssertTrue(
                names.contains("error") || names.contains("result"),
                "a refusal must be an event, not silence",
                file: file,
                line: line
            )
        }
    }

    func testEveryCheapCommandKeepsTheEnvelope() async throws {
        let cases: [(command: String, arguments: [String], code: Int32)] = [
            ("--version", ["--version", "--json"], 0),
            ("styles", ["styles", "--json"], 0),
            ("profiles", ["profiles", "--json"], 0),
            ("hideable", ["hideable", "--json"], 0),
            ("frobnicate", ["frobnicate", "--json"], 2),
            ("profiles", ["profiles", "show", "Nowhere", "--json"], 2),
            ("verify", ["verify", "/nonexistent-\(UUID().uuidString).img", "--json"], 1)
        ]
        for (command, arguments, expected) in cases {
            let made = try await run(arguments)
            XCTAssertEqual(made.code, expected, arguments.joined(separator: " "))
            assertEnvelope(made, command: command)
        }
    }

    func testARefusedBuildNamesEveryProblemInOneEvent() async throws {
        let made = try await run(["build", "nowhere-at-all", "--interval=zzz", "--overlap=63", "--json"])
        XCTAssertEqual(made.code, 2)
        assertEnvelope(made, command: "build")
        let carried = made.events.contains {
            ($0["event"] as? String) == "error" && (($0["refused"] as? [Any])?.count ?? 0) >= 2
        }
        XCTAssertTrue(carried, "\(made.events)")
        XCTAssertFalse(made.events.contains { ($0["event"] as? String) == "result" }, "\(made.events)")
    }

    func testExtractTypRefusesUnderJSONInsteadOfWaitingOnStdin() async throws {
        let made = try await run(["extract-typ", "/nonexistent.img", "--json"])
        XCTAssertEqual(made.code, 2)
        let message = made.events.compactMap { $0["message"] as? String }.joined()
        XCTAssertTrue(message.contains("without --json"), message)
    }
}

import XCTest

@testable import kmap

final class CLIOutputTests: XCTestCase {
    override func tearDown() {
        CLIOutput.begin(CLIOptions(), command: "test")
        super.tearDown()
    }

    func testTheStreamOpensAndClosesAndNumbersEveryLine() throws {
        let lines = try stream {
            CLIOutput.result(["styles": .array([])])
        }
        XCTAssertEqual(lines.map { $0["event"] as? String }, ["start", "result", "end"])
        XCTAssertEqual(lines.map { $0["seq"] as? Int }, [1, 2, 3])
        XCTAssertEqual(lines[0]["schema"] as? Int, CLIOutput.schema)
        XCTAssertEqual(lines[0]["command"] as? String, "test")
        XCTAssertEqual(lines[2]["ok"] as? Bool, true)
    }

    func testTheProseIsNotPrintedAtAllUnderJSON() {
        // Not even on standard error.
        let captured = CLILog.capture {
            CLIOutput.begin(CLIOptions(json: true, verbose: false), command: "test")
            CLILog.line("a table a person reads")
            CLIOutput.result(["ok": true])
        }
        XCTAssertFalse(captured.out.contains("a table a person reads"))
        XCTAssertEqual(captured.error, "")
        XCTAssertTrue(captured.out.contains("\"event\":\"result\""))
    }

    func testTextIsWhereItAlwaysWasWhenTheFlagIsAbsent() {
        let captured = CLILog.capture {
            CLIOutput.begin(CLIOptions(), command: "test")
            CLILog.line("a table a person reads")
            CLIOutput.result(["ok": true])
        }
        XCTAssertEqual(captured.out, "a table a person reads\n")
        XCTAssertEqual(captured.error, "")
    }

    func testAFailureIsOnlyAnEventUnderJSON() throws {
        var code: Int32 = 0
        let captured = CLILog.capture {
            CLIOutput.begin(CLIOptions(json: true, verbose: false), command: "test")
            code = CLIOutput.failure("no region with id \"nowhere\"", code: 2)
        }
        XCTAssertEqual(code, 2)
        XCTAssertEqual(captured.error, "")
        XCTAssertTrue(captured.out.contains("\"event\":\"error\""))
    }

    func testAFailureIsStillASentenceWithoutJSON() throws {
        var code: Int32 = 0
        let captured = CLILog.capture {
            CLIOutput.begin(CLIOptions(), command: "test")
            code = CLIOutput.failure("no region with id \"nowhere\"", code: 2)
        }
        XCTAssertEqual(code, 2)
        XCTAssertTrue(captured.error.contains("no region with id"))
    }

    func testALogEventCarriesItsSeverityKindStageAndFields() throws {
        let lines = try stream {
            CLIOutput.log(
                LogEvent(
                    text: "7 tile(s)",
                    severity: .info,
                    kind: .ok,
                    stage: "split",
                    fields: ["tiles": 7]
                )
            )
        }
        let event = lines[1]
        XCTAssertEqual(event["event"] as? String, "log")
        XCTAssertEqual(event["severity"] as? String, "info")
        XCTAssertEqual(event["kind"] as? String, "ok")
        XCTAssertEqual(event["stage"] as? String, "split")
        XCTAssertEqual((event["fields"] as? [String: Any])?["tiles"] as? Int, 7)
    }

    func testProgressIsRoundedToWholePercent() throws {
        let lines = try stream {
            CLIOutput.progress(stage: "split", fraction: 0.123456, overall: 0.456789)
        }
        XCTAssertEqual(lines[1]["fraction"] as? Double, 0.12)
        XCTAssertEqual(lines[1]["overall"] as? Double, 0.46)
    }

    func testNothingIsWrittenToTheStreamWhenTheAnswerIsText() {
        let captured = CLILog.capture {
            CLIOutput.begin(CLIOptions(), command: "test")
            CLIOutput.log(LogEvent(text: "compiling"))
            CLIOutput.stage("split", "running", title: "Splitting", detail: "")
            CLIOutput.progress(stage: "split", fraction: 0.5, overall: 0.5)
            CLIOutput.result(["ok": true])
        }
        XCTAssertEqual(captured.out, "")
    }

    private func stream(_ body: () -> Void) throws -> [[String: Any]] {
        let captured = CLILog.capture {
            CLIOutput.begin(CLIOptions(json: true, verbose: false), command: "test")
            body()
            CLIOutput.end(0)
        }
        return try captured.out.split(separator: "\n").map { line in
            let object = try JSONSerialization.jsonObject(with: Data(line.utf8))
            return try XCTUnwrap(object as? [String: Any])
        }
    }
}

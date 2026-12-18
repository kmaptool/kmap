import XCTest

@testable import kmap

final class DoctorAnswerTests: XCTestCase {
    private func report(_ tools: [ToolStatus], json: Bool = false) -> (code: Int32, out: String) {
        defer { CLIOutput.begin(CLIOptions(), command: "test") }
        var code: Int32 = -1
        let written = CLICapture.of {
            CLIOutput.begin(CLIOptions(json: json), command: "doctor")
            code = DoctorAnswer(tools: tools, settings: .default).give()
        }
        return (code, written.out)
    }

    private func tool(_ id: ToolID, ready: Bool = false, optional: Bool = false) -> ToolStatus {
        ToolStatus(id: id, name: id.rawValue, detail: "", isReady: ready, installable: true, isOptional: optional)
    }

    func testOnlyARequiredToolThatIsMissingFails() {
        for (tools, code) in [
            ([tool(.java, ready: true), tool(.bounds, optional: true)], Int32(0)),
            ([tool(.java, ready: true), tool(.mkgmap)], 1)
        ] {
            XCTAssertEqual(report(tools).code, code)
            XCTAssertTrue(report(tools, json: true).out.contains("\"ready\":\(code == 0)"))
        }
    }

    func testTheRowsStandInColumns() {
        var java = tool(.java, ready: true)
        java.version = "25"
        java.note = "no compiler"
        java.path = "/opt/java"
        let lines = report([java, tool(.mkgmap)]).out.components(separatedBy: "\n")
        XCTAssertEqual(
            Array(lines.prefix(3)),
            ["ok       java    25  no compiler", "         /opt/java", "MISSING  mkgmap  "]
        )
    }
}

import XCTest

@testable import kmap

final class RecoverAnswerTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")

    override func setUpWithError() throws { folder = try scratchFolder() }

    private func give(
        style: String = "[_id]\nFID=1\n[end]\n",
        out: String? = nil,
        sheet: String? = nil,
        library: URL? = nil
    ) throws -> (code: Int32, errors: [String], out: String?) {
        defer { CLIOutput.begin(CLIOptions(), command: "test") }
        var report = RecoveryReport(), code: Int32 = -1
        report.style = style
        report.sheet = "sheet"
        let path = { [folder] (name: String) in folder.path + "/" + name }
        let request = RecoverRequest(
            path: "a.img",
            extracts: [],
            downloadsMore: false,
            out: out.map(path),
            sheet: sheet.map(path)
        )
        let written = CLICapture.of {
            CLIOutput.begin(CLIOptions(json: true), command: "recover")
            code = RecoverAnswer(report: report, request: request, libraryStyle: library, more: nil).give()
        }.out
        let events = try written.split(separator: "\n").map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
        let data = try XCTUnwrap(events.first { $0["event"] as? String == "result" }?["data"] as? [String: Any])
        return (code, events.compactMap { $0["message"] as? String }, data["out"] as? String)
    }

    private func exists(_ name: String) -> Bool { FileTools.exists(folder.appendingPathComponent(name)) }

    func testNothingRecoveredIsAFailureOnlyWhereItWasToBeSaved() throws {
        XCTAssertEqual(try give(style: "").code, 0)
        let made = try give(style: "", out: "s.txt", sheet: "h.txt", library: URL(fileURLWithPath: "/lib.txt"))
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertEqual(made.errors, ["recover: nothing to save — no style was recovered"])
        XCTAssertNil(made.out)
        XCTAssertFalse(exists("s.txt"))
        XCTAssertTrue(exists("h.txt"))
    }

    func testAStyleWrittenIsNamedThoughTheLibraryFails() throws {
        let outside = folder.appendingPathComponent("not-the-library.txt")
        let made = try give(out: "s.txt", sheet: "h.txt", library: outside)
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertEqual(made.errors.count, 1)
        XCTAssertEqual(made.out, folder.path + "/s.txt")
        XCTAssertTrue(exists("s.txt") && exists("h.txt"))
        XCTAssertFalse(exists("not-the-library.txt"))
    }

    func testASheetIsWrittenThoughTheStyleIsNot() throws {
        let made = try give(out: "no/s.txt", sheet: "h.txt")
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertNil(made.out)
        XCTAssertTrue(exists("h.txt"))
    }
}

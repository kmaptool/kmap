import XCTest

@testable import kmap

final class RecoveredStyleOutputTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("recovered-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testTheStyleIsWrittenInItsCodePage() throws {
        var report = RecoveryReport()
        report.style = "[_id]\nCodePage=1251\n[end]\n; Дорога\n"
        report.codePage = 1251
        let out = folder.appendingPathComponent("style.txt")
        var code: Int32? = 0
        let printed = CLICapture.of { code = RecoveredStyleOutput.writeStyle(of: report, to: out.path) }
        XCTAssertNil(code)
        XCTAssertTrue(printed.out.contains("style -> "))
        let written = try Data(contentsOf: out)
        XCTAssertEqual(written, TypSource.bytesOfWritten(report.style, codePage: 1251))
    }

    func testTheSheetIsWrittenWhereAsked() throws {
        var report = RecoveryReport()
        report.sheet = "line 0x07 highway=track"
        let sheet = folder.appendingPathComponent("sheet.txt")
        var codes: [Int32?] = []
        let printed = CLICapture.of {
            codes = [nil, sheet.path, folder.path + "/no/s.txt"].map {
                RecoveredStyleOutput.writeSheet(of: report, to: $0)
            }
        }
        XCTAssertEqual(codes, [nil, nil, CLIExit.failed])
        XCTAssertEqual(printed.out, "\nsheet -> \(sheet.path)\n")
        XCTAssertTrue(printed.error.hasPrefix("cannot write the sheet to "), printed.error)
        XCTAssertEqual(try String(contentsOf: sheet, encoding: .utf8), report.sheet + "\n")
    }
}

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

    func testNothingRecoveredAndNothingAskedIsNoFailure() {
        var code: Int32? = 0
        _ = CLILog.capture { code = RecoveredStyleOutput.save(RecoveryReport(), to: nil, attach: nil) }
        XCTAssertNil(code)
    }

    func testNothingRecoveredButAFileAskedForIsRefused() {
        let out = folder.appendingPathComponent("style.txt")
        var code: Int32?
        let printed = CLILog.capture { code = RecoveredStyleOutput.save(RecoveryReport(), to: out.path, attach: nil) }
        XCTAssertEqual(code, CLIOutput.Exit.failed)
        XCTAssertTrue(printed.error.contains("no style was recovered"))
        XCTAssertFalse(FileTools.exists(out))
    }

    func testTheStyleIsWrittenInItsCodePage() throws {
        var report = RecoveryReport()
        report.style = "[_id]\nCodePage=1251\n[end]\n; Дорога\n"
        report.codePage = 1251
        let out = folder.appendingPathComponent("style.txt")
        var code: Int32? = 0
        let printed = CLILog.capture { code = RecoveredStyleOutput.save(report, to: out.path, attach: nil) }
        XCTAssertNil(code)
        XCTAssertTrue(printed.out.contains("style -> "))
        let written = try Data(contentsOf: out)
        XCTAssertEqual(written, TypSource.bytesOfWritten(report.style, codePage: 1251))
    }
}

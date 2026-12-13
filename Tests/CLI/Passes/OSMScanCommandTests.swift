import XCTest

@testable import kmap

final class OSMScanCommandTests: XCTestCase {
    func testADumpWithoutTheRehearsalIsRefused() {
        var code: Int32 = 0
        let written = CLICapture.of { code = OSMScanCommand(arguments: ["a.pbf", "--dump=t.txt"]).run() }
        XCTAssertEqual(code, CLIExit.refused)
        XCTAssertEqual(written.error, "--dump is used only with --load\n")
    }
}

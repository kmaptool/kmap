import XCTest

@testable import kmap

final class InstallCommandTests: XCTestCase {
    func testAWrongLineInstallsNothing() async {
        for (line, why) in [
            (["--x"], "unknown option for kmap install: --x"), (["java", "unzip"], "1 tool at a time, 2 given"),
            (["nosuch"], "tool not found: nosuch"), (["--download"], "--download is used only with java"),
            (["mkgmap", "--download"], "--download is used only with java")
        ] {
            var code: Int32 = 0
            let written = await CLICapture.awaiting { code = await InstallCommand(arguments: line).run() }
            XCTAssertEqual(code, CLIExit.refused, why)
            XCTAssertTrue(written.error.contains(why) && written.error.hasSuffix("try: kmap install --help\n"), why)
        }
    }
}

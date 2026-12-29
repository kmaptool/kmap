import XCTest

@testable import kmap

final class BuildAnswerTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1000)

    private func give(_ change: (inout BuildSnapshot) -> Void) -> (code: Int32, out: String, error: String) {
        var snapshot = BuildSnapshot(
            stages: [],
            finished: true,
            failure: nil,
            cancelled: false,
            outputs: [],
            startedAt: start,
            finishedAt: start.addingTimeInterval(5)
        )
        change(&snapshot)
        var code: Int32 = 0
        let written = CLICapture.of { code = BuildAnswer(snapshot: snapshot).give() }
        return (code, written.out, written.error)
    }

    func testAFinishedBuildNamesItsFiles() {
        let made = give {
            $0.outputs = [BuildOutput(name: "kmap.img", url: URL(fileURLWithPath: "/maps/a/kmap.img"), size: 2_000_000)]
        }
        XCTAssertEqual(made.code, 0)
        XCTAssertEqual(
            made.out,
            "\nkmap.img  \(Fmt.bytes(2_000_000))\n\(PathText.display(URL(fileURLWithPath: "/maps/a")))\n"
        )
    }

    func testAFailureAndAStopAreToldApart() {
        let failed = give { $0.failure = "no space" }
        XCTAssertEqual(failed.code, CLIExit.failed)
        XCTAssertEqual(failed.error, "\nfailed: no space\n")
        XCTAssertEqual(failed.out, "")
        let stopped = give { $0.cancelled = true }
        XCTAssertEqual(stopped.code, CLIExit.cancelled)
        XCTAssertEqual(stopped.out, "\ncancelled\n")
        XCTAssertEqual(give { _ in }.code, CLIExit.failed, "done, and nothing to show for it")
    }
}

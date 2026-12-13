import XCTest

@testable import kmap

final class ToolInstallsTests: XCTestCase {
    private let tools = ["unzip", "mkgmap"].map {
        ToolStatus(id: $0, name: $0.uppercased(), detail: "", state: .missing, installable: true)
    }

    private var plan: @Sendable () -> [ToolStatus] { { [tools] in tools } }

    private func run(_ installs: ToolInstalls) async -> (code: Int32?, out: String, error: String) {
        var code: Int32?
        let written = await CLICapture.awaiting { code = await installs.run() }
        return (code, written.out, written.error)
    }

    func testToolsAreInstalledInTurnWithTheirLog() async {
        let made = await run(ToolInstalls(plan: plan) { id, log, _ in log.append("got \(id)") })
        XCTAssertNil(made.code)
        XCTAssertEqual(
            made.out.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) },
            ["── installing UNZIP", "got unzip", "── installing MKGMAP", "got mkgmap"]
        )
    }

    func testAFailureEndsTheRun() async {
        let asked = Locked<[String]>([])
        let made = await run(
            ToolInstalls(plan: plan) { id, _, _ in
                asked.withLock { $0.append(id) }
                throw InstallStandIn.Failed()
            }
        )
        XCTAssertEqual(made.code, CLIExit.failed)
        XCTAssertEqual(made.error, "failed: did not work\n")
        XCTAssertEqual(asked.withLock { $0 }, ["unzip"])
    }

    func testACancelStopsTheInstallUnderWayAndTheNext() async {
        let asked = Locked<[String]>([])
        let installs = ToolInstalls(plan: plan) { id, _, _ in
            asked.withLock { $0.append(id) }
            try await Task.sleep(nanoseconds: 60_000_000_000)
        }
        let made = Locked<(code: Int32?, out: String)>((nil, ""))
        let work = Task { [self] in
            let ended = await run(installs)
            made.withLock { $0 = (ended.code, ended.out) }
        }
        while asked.withLock({ $0.isEmpty }) { try? await Task.sleep(nanoseconds: 1_000_000) }
        work.cancel()
        await work.value
        XCTAssertEqual(made.withLock { $0.code }, CLIExit.cancelled)
        XCTAssertTrue(made.withLock { $0.out }.hasSuffix("\ncancelled\n"))
        XCTAssertEqual(asked.withLock { $0 }, ["unzip"])
    }

    /// As mkgmap waits for Java.
    func testAToolThatBecomesInstallableIsInstalledToo() async {
        let asked = Locked<[String]>([])
        let made = await run(
            ToolInstalls(plan: { [tools] in asked.withLock { $0.isEmpty } ? [tools[0]] : [tools[1]] }) { id, _, _ in
                asked.withLock { $0.append(id) }
            }
        )
        XCTAssertNil(made.code)
        XCTAssertEqual(asked.withLock { $0 }, ["unzip", "mkgmap"])
    }
}

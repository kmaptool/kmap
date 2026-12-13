import XCTest

@testable import kmap

final class InstallPlanTests: XCTestCase {
    func testAToolComesAfterWhatItNeeds() {
        XCTAssertEqual(InstallPlan.prerequisitesFirst(["mkgmap", "unzip"]), ["unzip", "mkgmap"])
        XCTAssertEqual(
            InstallPlan.prerequisitesFirst(["mkgmap-patch", "java", "mkgmap", "unzip"]),
            ["java", "unzip", "mkgmap", "mkgmap-patch"]
        )
        // What is not being installed is not added.
        XCTAssertEqual(InstallPlan.prerequisitesFirst(["mkgmap", "sea"]), ["mkgmap", "sea"])
    }

    private func tool(
        _ id: String,
        _ state: ToolStatus.State,
        optional: Bool = false,
        installable: Bool = true
    ) -> ToolStatus {
        ToolStatus(id: id, name: id, detail: "", state: state, installable: installable, isOptional: optional)
    }

    private func plan(_ status: [ToolStatus], _ requested: String? = nil, downloading: Bool = false) -> [String] {
        InstallPlan.tools(status, requested: requested, downloading: downloading).map(\.id)
    }

    /// An optional pack is up to 2.5 GB.
    func testABareInstallLeavesTheOptionalPacks() {
        let status = [
            tool("mkgmap", .missing), tool("bounds", .missing, optional: true), tool("unzip", .missing),
            tool("java", .ready), tool("vm", .missing, installable: false)
        ]
        XCTAssertEqual(plan(status), ["unzip", "mkgmap"])
        XCTAssertEqual(plan(status, "bounds"), ["bounds"])
        XCTAssertEqual(plan(status, "java"), [])
        XCTAssertEqual(plan(status, "vm"), [])
    }

    func testJavaIsDownloadedEvenWhereThereIsOne() {
        XCTAssertEqual(plan([tool("java", .ready)], "java", downloading: true), ["java"])
    }

    func testAMissingToolThatCannotBeInstalledIsAFailure() {
        var waiting = tool("mkgmap", .missing, installable: false)
        waiting.note = "needs Java first"
        func nothing(_ requested: String?) -> (code: Int32, out: String, error: String) {
            var code: Int32 = -1
            let written = CLICapture.of {
                code = InstallPlan.nothingToDo([waiting, tool("java", .ready)], requested: requested)
            }
            return (code, written.out, written.error)
        }
        XCTAssertEqual(nothing("mkgmap").code, CLIExit.failed)
        XCTAssertEqual(nothing("mkgmap").error, "mkgmap cannot be installed automatically: needs Java first\n")
        XCTAssertEqual(nothing("java").out, "java is already installed\n")
        XCTAssertEqual(nothing(nil).error, nothing("mkgmap").error)
        XCTAssertEqual(nothing("mkgmap-patch").error, "mkgmap-patch cannot be installed before mkgmap\n")
        XCTAssertEqual(nothing("unzip").out, "unzip is already installed\n", "not listed where it is there")
    }
}

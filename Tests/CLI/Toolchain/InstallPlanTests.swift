import XCTest

@testable import kmap

final class InstallPlanTests: XCTestCase {
    func testAToolComesAfterWhatItNeeds() {
        XCTAssertEqual(InstallPlan.prerequisitesFirst([.mkgmap, .unzip]), [.unzip, .mkgmap])
        XCTAssertEqual(
            InstallPlan.prerequisitesFirst([.patch, .java, .mkgmap, .unzip]),
            [.java, .unzip, .mkgmap, .patch]
        )
        XCTAssertEqual(InstallPlan.prerequisitesFirst([.mkgmap, .sea]), [.mkgmap, .sea])
    }

    private func tool(
        _ id: ToolID,
        ready: Bool = false,
        optional: Bool = false,
        installable: Bool = true
    ) -> ToolStatus {
        ToolStatus(
            id: id,
            name: id.rawValue,
            detail: "",
            isReady: ready,
            installable: installable,
            isOptional: optional
        )
    }

    private func plan(_ status: [ToolStatus], _ requested: ToolID? = nil, downloading: Bool = false) -> [ToolID] {
        InstallPlan.tools(status, requested: requested, downloading: downloading).map(\.id)
    }

    /// An optional pack is up to 2.5 GB.
    func testABareInstallLeavesTheOptionalPacks() {
        let status = [
            tool(.mkgmap), tool(.bounds, optional: true), tool(.unzip),
            tool(.java, ready: true), tool(.patch, installable: false)
        ]
        XCTAssertEqual(plan(status), [.unzip, .mkgmap])
        XCTAssertEqual(plan(status, .bounds), [.bounds])
        XCTAssertEqual(plan(status, .java), [])
        XCTAssertEqual(plan(status, .patch), [])
    }

    func testJavaIsDownloadedEvenWhereThereIsOne() {
        XCTAssertEqual(plan([tool(.java, ready: true)], .java, downloading: true), [.java])
    }

    func testAMissingToolThatCannotBeInstalledIsAFailure() {
        var waiting = tool(.mkgmap, installable: false)
        waiting.note = "needs Java first"
        func nothing(_ requested: ToolID?) -> (code: Int32, out: String, error: String) {
            var code: Int32 = -1
            let written = CLICapture.of {
                code = InstallPlan.nothingToDo([waiting, tool(.java, ready: true)], requested: requested)
            }
            return (code, written.out, written.error)
        }
        XCTAssertEqual(nothing(.mkgmap).code, CLIExit.failed)
        XCTAssertEqual(nothing(.mkgmap).error, "mkgmap cannot be installed automatically: needs Java first\n")
        XCTAssertEqual(nothing(.java).out, "java is already installed\n")
        XCTAssertEqual(nothing(nil).error, nothing(.mkgmap).error)
        XCTAssertEqual(nothing(.patch).error, "mkgmap-patch cannot be installed before mkgmap\n")
        XCTAssertEqual(nothing(.unzip).out, "unzip is already installed\n", "not listed where it is there")
    }
}

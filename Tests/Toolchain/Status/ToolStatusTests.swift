import XCTest

@testable import kmap

final class ToolStatusTests: XCTestCase {
    private func tool(_ id: ToolID, ready: Bool, more: Bool = false) -> ToolStatus {
        ToolStatus(
            id: id,
            name: id.rawValue,
            detail: "",
            isReady: ready,
            installable: true,
            moreToInstall: more
        )
    }

    func testAToolWithAPartMissingStillTakesAnInstall() {
        XCTAssertFalse(tool(.java, ready: true, more: true).isFinished)
        XCTAssertTrue(tool(.java, ready: true).isFinished)
        XCTAssertFalse(tool(.mkgmap, ready: false).isFinished)
    }

    func testWhatABuildNeedsIsJavaAndThenMkgmap() {
        for (tools, missing) in [
            ([tool(.mkgmap, ready: false), tool(.java, ready: false), tool(.sea, ready: false)], [.java, .mkgmap]),
            ([tool(.java, ready: true), tool(.mkgmap, ready: false)], [.mkgmap]),
            ([tool(.java, ready: true), tool(.mkgmap, ready: true)], [])
        ] as [([ToolStatus], [ToolID])] {
            XCTAssertEqual(ToolStatus.missing(in: tools).map(\.id), missing)
        }
    }
}

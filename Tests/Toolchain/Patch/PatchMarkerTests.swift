import XCTest

@testable import kmap

final class PatchMarkerTests: XCTestCase {
    func testWhatIsWrittenIsReadBack() {
        for release in [21, nil] {
            let text = PatchMarker.text(revision: "4924", release: release)
            XCTAssertEqual(PatchMarker.parse(text), PatchState(version: MkgmapPatch.version, release: release))
        }
        XCTAssertEqual(PatchMarker.parse("patch-version: 22\r\nclass-release: 21\r\n").release, 21)
        XCTAssertEqual(PatchMarker.parse("option: --x-shape-clip-overlap\n").version, 1, "before the numbers")
    }
}

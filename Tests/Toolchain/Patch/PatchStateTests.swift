import XCTest

@testable import kmap

final class PatchStateTests: XCTestCase {
    private let current = MkgmapPatch.version

    func testAPatchIsTooNewOnlyForAnOlderJavaThatCouldRunAny() {
        for (release, runtime, isTooNew) in [
            (25, 21, true), (21, 25, false), (21, 21, false), (nil, 21, false), (25, nil, false), (8, 7, false)
        ] as [(Int?, Int?, Bool)] {
            XCTAssertEqual(PatchState(version: 1, release: release).isTooNew(for: runtime), isTooNew)
        }
    }

    func testOnlyAnOlderPatchIsNotCurrent() {
        for (version, isPresent, isCurrent) in [
            (0, false, false), (1, true, false), (current - 1, true, false), (current, true, true),
            (current + 5, true, true)
        ] {
            let state = PatchState(version: version)
            XCTAssertEqual([state.isPresent, state.isCurrent], [isPresent, isCurrent], "\(version)")
        }
    }
}

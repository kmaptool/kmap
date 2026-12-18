import XCTest

@testable import kmap

final class PatchTargetTests: XCTestCase {
    func testThePatchIsCompiledForAnOlderJavaThatRunsIt() {
        XCTAssertEqual(PatchTarget(kit: 25, runtime: 21).options, ["--release", "21"])
        XCTAssertEqual(PatchTarget(kit: 25, runtime: 8).options, ["--release", "8"])
    }

    func testTheSameOrANewerRuntimeTakesTheJDKsOwnTarget() {
        XCTAssertEqual(PatchTarget(kit: 25, runtime: 25).options, [])
        XCTAssertEqual(PatchTarget(kit: 21, runtime: 25).options, [])
        // A JDK 8 has no `--release`.
        XCTAssertEqual(PatchTarget(kit: 8, runtime: 8).options, [])
        XCTAssertEqual(PatchTarget(kit: nil, runtime: 21).options, [])
        XCTAssertEqual(PatchTarget(kit: 25, runtime: nil).options, [])
        XCTAssertEqual(PatchTarget(kit: 8, runtime: 7).options, [])
    }

    func testTheMarkerRecordsTheReleaseTheClassesAreFor() {
        XCTAssertEqual(PatchTarget(kit: 25, runtime: 21).release, 21)
        XCTAssertEqual(PatchTarget(kit: 25, runtime: 27).release, 25)
        XCTAssertEqual(PatchTarget(kit: 25, runtime: nil).release, 25)
        XCTAssertEqual(PatchTarget(kit: 8, runtime: 8).release, 8)
        XCTAssertNil(PatchTarget(kit: nil, runtime: 21).release)
    }
}

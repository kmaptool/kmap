import XCTest

@testable import kmap

final class MkgmapReleaseTests: XCTestCase {
    func testThePatchedSourceIsTheInstalledRelease() {
        let revision = MkgmapRelease.download.file.allMatches("[0-9]+").first
        XCTAssertNotNil(revision.flatMap { MkgmapRelease.sources[$0] })
    }
}

import XCTest

@testable import kmap

/// The names of the locks.
final class DownloadLockTests: XCTestCase {
    /// 2 sources keep tiles of 1 name, each in its folder: neither waits on the other.
    func testTilesOfOneNameInTwoFoldersAreLockedApart() {
        let tile = "N45E006.assembling"
        XCTAssertNotEqual(
            DownloadLock.file(for: URL(fileURLWithPath: "/cache/copernicus-tif/\(tile)")),
            DownloadLock.file(for: URL(fileURLWithPath: "/cache/fabdem-tif/\(tile)"))
        )
    }
}

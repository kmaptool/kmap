import XCTest

@testable import kmap

final class InstallLockTests: XCTestCase {
    /// Other versions of kmap hold the same files.
    func testTheNamesOfTheFiles() {
        XCTAssertEqual(
            [InstallLock.mkgmap, .java].map(\.file.lastPathComponent),
            ["mkgmap-install.lock", "java-install.lock"]
        )
    }

    func testAHeldLockIsRefused() throws {
        let held = try InstallLock.java.hold()
        XCTAssertThrowsError(try InstallLock.java.hold())
        XCTAssertNoThrow(try InstallLock.mkgmap.hold())
        withExtendedLifetime(held) {}
    }
}

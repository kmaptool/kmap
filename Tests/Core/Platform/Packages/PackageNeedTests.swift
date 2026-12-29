import XCTest

@testable import kmap

final class PackageNeedTests: XCTestCase {
    func testEveryNeedIsEitherInstallableOrHasAnAddress() {
        // But for unzip, as a zip opens on every machine.
        XCTAssertNotNil(PackageNeed.java.homepage)
        XCTAssertNil(PackageNeed.unzip.homepage)
    }
}

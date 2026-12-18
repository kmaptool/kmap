import XCTest

@testable import kmap

final class InstallabilityTests: XCTestCase {
    func testAPasswordKeepsAPackageFromBeingInstalled() {
        XCTAssertTrue(Installability(manager: .apt, unattended: true).canInstall(.unzip))
        XCTAssertFalse(Installability(manager: .apt, unattended: false).canInstall(.unzip))
        XCTAssertFalse(Installability(manager: .winget, unattended: true).canInstall(.unzip), "not in its catalogue")
        XCTAssertFalse(Installability(manager: nil, unattended: false).canInstall(.java))
    }

    func testOnlyJavaCanBeHadWithoutAPackageManager() {
        let none = Installability(manager: nil, unattended: false)
        XCTAssertEqual(none.canProvide(.java), AdoptiumCatalog.isAvailable())
        XCTAssertFalse(none.canProvide(.unzip))
        XCTAssertNotEqual(none.note(.unzip), t("kmap can install this"))
    }
}

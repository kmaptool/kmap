import XCTest

@testable import kmap

/// A field missing from the file has its default. The synthesized decoder would throw.
final class SettingsTests: XCTestCase {
    func testTheHeapIsExplicitWhenSetAndSensibleWhenNot() {
        var settings = Settings.default
        settings.javaHeapGB = 12
        XCTAssertEqual(settings.resolvedHeapGB, 12)
        settings.javaHeapGB = 0
        // Half of the memory, from 2 to 24 GB.
        XCTAssertGreaterThanOrEqual(settings.resolvedHeapGB, 2)
        XCTAssertLessThanOrEqual(settings.resolvedHeapGB, 24)
    }

    func testAnEmptyWorkFolderMeansTheDefaultRatherThanTheRootOfTheDisk() {
        var settings = Settings.default
        settings.workDirectory = ""
        XCTAssertEqual(settings.workURL, Paths.work)
        settings.workDirectory = "~/scratch"
        XCTAssertFalse(settings.workURL.path.hasPrefix("~"))
        XCTAssertTrue(settings.workURL.path.hasSuffix("/scratch"))
    }
}

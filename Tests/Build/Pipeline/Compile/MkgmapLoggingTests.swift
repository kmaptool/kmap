import XCTest

@testable import kmap

final class MkgmapLoggingTests: XCTestCase {
    func testTheConsoleKeepsMkgmapsOwnFormatAndOnlyTheMainClassGoesToTheFile() {
        let settings = MkgmapLogging.properties
        XCTAssertTrue(
            settings.contains("java.util.logging.ConsoleHandler.formatter=uk.me.parabola.log.UsefulFormatter")
        )
        XCTAssertTrue(settings.contains("uk.me.parabola.mkgmap.main.Main.handlers=java.util.logging.FileHandler"))
        XCTAssertTrue(settings.contains("java.util.logging.FileHandler.pattern=\(MkgmapFiles.name)"))
    }
}

import XCTest

@testable import kmap

final class BuildCommandTests: XCTestCase {
    func testTheFoldersAreThoseOfTheRun() {
        var settings = Settings.default
        settings.keepWorkFiles = false
        let before = settings
        BuildCommand.apply(CLIFlags(["austria"]), to: &settings)
        XCTAssertEqual(settings.outputDirectory, before.outputDirectory)
        XCTAssertEqual(settings.workDirectory, before.workDirectory)
        XCTAssertFalse(settings.keepWorkFiles)
        BuildCommand.apply(CLIFlags(["--out=/maps", "--work=/scratch", "--keep-work"]), to: &settings)
        XCTAssertEqual(settings.outputDirectory, "/maps")
        XCTAssertEqual(settings.workDirectory, "/scratch")
        XCTAssertTrue(settings.keepWorkFiles)
    }
}

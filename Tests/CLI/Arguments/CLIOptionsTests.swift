import XCTest

@testable import kmap

final class CLIOptionsTests: XCTestCase {
    func testTheSharedFlagsAreTakenOutOfTheArguments() {
        let (rest, options) = CLIOptions.take(from: ["regions", "--json", "austria"])
        XCTAssertEqual(rest, ["regions", "austria"])
        XCTAssertTrue(options.json)
        XCTAssertFalse(options.verbose)
    }

    func testACommandsOwnFlagsAreLeftAlone() {
        let (rest, _) = CLIOptions.take(from: [
            "build", "austria", "--parts=2",
            "--verbose"
        ])
        XCTAssertEqual(rest, ["build", "austria", "--parts=2"])
    }

    func testVerboseLowersWhatIsShown() {
        XCTAssertEqual(CLIOptions().showing, .info)
        XCTAssertEqual(CLIOptions(json: false, verbose: true).showing, .debug)
    }
}

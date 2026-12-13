import XCTest

@testable import kmap

final class BuildArgumentsTests: XCTestCase {
    private func refusal(_ arguments: [String]) -> String? {
        BuildArguments.refusal(of: CLIFlags(arguments, valued: BuildOptionNames.valued), in: arguments)
    }

    func testOneRegionIsWhatBuildTakes() {
        XCTAssertNil(refusal(["austria", "--interval", "20"]))
    }

    func testAMistypedOptionIsNamedRatherThanItsValueTakenForARegion() throws {
        let said = try XCTUnwrap(refusal(["austria", "--intreval", "20"]))
        XCTAssertTrue(said.contains("unknown option for kmap build: --intreval"), said)
        XCTAssertFalse(said.contains("e.g. austria+germany"), said)
    }

    func testAnUnquotedMapNameIsSaidToWantQuotes() throws {
        for arguments in [
            ["austria", "--map-name", "Dolor", "Sit", "Amet"],
            ["austria", "--map-name=Dolor", "Sit"],
            ["--map-name", "Dolor", "Sit", "austria"]
        ] {
            let said = try XCTUnwrap(refusal(arguments))
            XCTAssertTrue(said.contains("is written in quotes"), "\(arguments): \(said)")
            XCTAssertFalse(said.contains("Sit"), "what was typed is not repeated: \(said)")
        }
        // The words may be regions as well, so the refusal names both fixes.
        let either = try XCTUnwrap(refusal(["--map-name=Lorem", "austria", "germany"]))
        XCTAssertTrue(either.contains("is written in quotes") && either.contains("joined with +"), either)
        XCTAssertNil(refusal(["austria", "--map-name", "Lorem"]))
        let regions = try XCTUnwrap(refusal(["austria", "germany", "--map-name=Lorem"]))
        XCTAssertTrue(regions.contains("unexpected argument for kmap build: germany — several regions"), regions)
    }

    func testASecondRegionIsSaidToBeOne() throws {
        let said = try XCTUnwrap(refusal(["austria", "germany"]))
        XCTAssertTrue(said.contains("unexpected argument for kmap build: germany — several regions"), said)
    }

    func testAValueAfterASpaceIsSaidToWantAnEqualsSign() throws {
        let said = try XCTUnwrap(refusal(["austria", "--descriptions", "ru"]))
        XCTAssertTrue(said.contains("--descriptions=ru"), said)
        XCTAssertFalse(said.contains("e.g. austria+germany"), said)
    }

    func testASwitchBeforeASecondRegionIsNoValue() throws {
        let said = try XCTUnwrap(refusal(["austria", "--keep-work", "germany"]))
        XCTAssertTrue(said.contains("unexpected argument for kmap build: germany — several regions"), said)
    }

    func testTheSpacedValueIsFoundBeforeTheRegionToo() throws {
        let said = try XCTUnwrap(refusal(["--descriptions", "ru", "austria"]))
        XCTAssertTrue(said.contains("--descriptions=ru"), said)
    }

    func testNoRegionAtAllIsAsked() {
        XCTAssertEqual(refusal(["--interval", "20"]), BuildRegions.noneNamed)
    }
}

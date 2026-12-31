import XCTest

@testable import kmap

@MainActor
final class ProfileSummaryTests: XCTestCase {
    func testCardFilesAreSummedUpByHowTheyAreCut() async {
        let lines = ProfileSummary.lines(of: BuildChoices(), styles: [])
        XCTAssertTrue(lines.contains(SplitMode.fitCard.label))
        XCTAssertFalse(lines.contains(OutputFormat.img.label), "the default format goes unsaid")
    }

    /// By its name, not its id.
    func testTheStyleIsNamedAsTheFormNamesIt() async {
        var choices = BuildChoices()
        let style = MapStyle(
            id: "typ:mine",
            name: "mine",
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 6300,
            productID: 1
        )
        choices.styleID = style.id
        XCTAssertTrue(ProfileSummary.lines(of: choices, styles: [style]).contains(t("style: %@", "mine")))
        XCTAssertTrue(
            ProfileSummary.lines(of: choices, styles: []).contains(t("style: %@", "typ:mine")),
            "unknown: its id"
        )
    }

    func testAFolderIsNamedInsteadOfACut() async {
        var choices = BuildChoices()
        choices.format = OutputFormat.gmap.rawValue
        let lines = ProfileSummary.lines(of: choices, styles: [])
        XCTAssertTrue(lines.contains(OutputFormat.gmap.label))
        XCTAssertFalse(lines.contains(SplitMode.fitCard.label), "a folder is never cut")

        choices.format = OutputFormat.both.rawValue
        let both = ProfileSummary.lines(of: choices, styles: [])
        XCTAssertTrue(both.contains(SplitMode.fitCard.label))
        XCTAssertTrue(both.contains(OutputFormat.both.label))
    }
}

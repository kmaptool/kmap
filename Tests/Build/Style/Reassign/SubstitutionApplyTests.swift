import XCTest

@testable import kmap

final class SubstitutionApplyTests: RuleTestCase {
    func testAnExactLineIsReplaced() throws {
        try files.write("a=b [0x10 resolution 24]\nc=d [0x20 resolution 24]\n", to: "points")
        let result = try SubstitutionApply(
            "@@ points\n- a=b [0x10 resolution 24]\n+ a=b [0x11 resolution 24]\n"
        ).apply(to: files)
        XCTAssertEqual(result.applied, 1)
        XCTAssertTrue(result.missed.isEmpty)
        XCTAssertEqual(try read("points"), "a=b [0x11 resolution 24]\nc=d [0x20 resolution 24]\n")
    }

    func testASubstitutionThatNoLongerMatchesIsReportedNotGuessed() throws {
        let stock = "a=b [0x10 resolution 24]\n"
        try files.write(stock, to: "points")
        let result = try SubstitutionApply(
            "@@ points\n- nothing=like-this [0x10 resolution 24]\n+ x=y [0x11 resolution 24]\n"
        ).apply(to: files)
        XCTAssertEqual(result.applied, 0)
        XCTAssertEqual(result.missed.count, 1)
        XCTAssertTrue(result.missed[0].hasPrefix("points:"))
        XCTAssertEqual(try read("points"), stock)
    }

    func testARuleTheHidePassSilencedIsBookkeepingNotAMiss() throws {
        try files.write("a=b [0x00 resolution 24] # kmap: hidden\n", to: "points")
        let result = try SubstitutionApply(
            "@@ points\n- a=b [0x10 resolution 24]\n+ a=b [0x11 resolution 24]\n"
        ).apply(to: files)
        XCTAssertEqual(result.hidden, 1)
        XCTAssertTrue(result.missed.isEmpty)
    }

    func testARuleWhoseLabelWasTranslatedIsStillTheSameRule() throws {
        // The sheet has English labels and other resolutions than the build.
        try files.write("ford=yes { name 'Brod' } [0x10 resolution 21]\n", to: "points")
        let result = try SubstitutionApply(
            "@@ points\n- ford=yes { name 'Ford' } [0x10 resolution 22]\n"
                + "+ ford=yes { name 'Ford' } [0x11 resolution 22]\n"
        ).apply(to: files)
        XCTAssertEqual(result.applied, 1, "\(result.missed)")
        let text = try read("points")
        XCTAssertTrue(text.contains("[0x11"))
        XCTAssertTrue(text.contains("'Brod'"), "the build's own label stays")
        XCTAssertFalse(text.contains("[0x10"))
    }

    func testATwoLineRuleTakenAtAnotherResolutionIsStillRetyped() throws {
        try files.write(
            "x=y [0x05 resolution 24]\ncuisine=american | cuisine=burger\n    [0x2a01 resolution 24]\n",
            to: "points"
        )
        let result = try SubstitutionApply(
            "@@ points\n- cuisine=american | cuisine=burger\n-     [0x2a01 resolution 23-23]\n"
                + "+ cuisine=american | cuisine=burger\n+     [0x2a0f resolution 23-23]\n"
        ).apply(to: files)
        XCTAssertEqual(result.applied, 1, "\(result.missed)")
        XCTAssertEqual(
            try read("points"),
            "x=y [0x05 resolution 24]\ncuisine=american | cuisine=burger\n    [0x2a0f resolution 24]\n",
            "retyped where it stands, with no line stacked above"
        )
    }

    func testTheWholeConditionMustMatchNotAPrefixOfIt() throws {
        let stock = "highway=motorway & fast=yes [0x01 resolution 20]\n"
        try files.write(stock, to: "lines")
        let result = try SubstitutionApply(
            "@@ lines\n- highway=motorway { name 'x' } [0x01 resolution 18]\n"
                + "+ highway=motorway { name 'x' } [0x02 resolution 18]\n"
        ).apply(to: files)
        XCTAssertEqual(result.applied, 0)
        XCTAssertEqual(try read("lines"), stock)
    }

    func testACommentEndsAMinusRunInsteadOfJoiningEntries() throws {
        // Only adjacent `-` lines are 1 entry.
        try files.write(
            """
            sport=airport [0x2d0b resolution 24]
            amenity=prison [0x3007 resolution 24]
            two=lines [0x10 resolution 24]
                [0x11 resolution 22]
            """,
            to: "points"
        )

        let sheet = """
            @@ points
            - sport=airport [0x2d0b resolution 24]

            # prose between entries
            - amenity=prison [0x3007 resolution 24]
            + amenity=prison [0x661a resolution 24]
            - two=lines [0x10 resolution 24]
            -     [0x11 resolution 22]
            + two=lines [0x12 resolution 24]
            """
        let result = try SubstitutionApply(sheet).apply(to: files)
        XCTAssertEqual(result.missed, [])
        XCTAssertEqual(result.applied, 3)
        let text = try read("points")
        XCTAssertFalse(text.contains("sport=airport"), "a - with no + deletes the rule")
        XCTAssertTrue(text.contains("amenity=prison [0x661a resolution 24]"))
        XCTAssertTrue(text.contains("two=lines [0x12 resolution 24]"))
        XCTAssertFalse(
            text.contains("[0x11 resolution 22]"),
            "adjacent - lines are still one two-line anchor"
        )
    }

    func testAHiddenRuleIsKnownByItsOwnLine() {
        let text = """
            # place=isolated_dwelling & name=* was moved here
            place=isolated_dwelling & name=* [0x0b00 resolution 24]
            # office=government [0x3007 resolution 24]  # kmap: hidden
            """
        XCTAssertFalse(SubstitutionApply.isHidden("place=isolated_dwelling & name=* [0x0b00 resolution 22]", in: text))
        XCTAssertTrue(SubstitutionApply.isHidden("office=government [0x3008 resolution 24]", in: text))
        let shops = "shop=car [0x2f07 resolution 22]\n# shop=car_repair [0x2f03 resolution 24]  # kmap: hidden"
        XCTAssertFalse(SubstitutionApply.isHidden("shop=car [0x2f07 resolution 24]", in: shops))
        let well = "# a=b & \(JavaPattern.nameSaying("колод")) [0x01]  # kmap: hidden"
        XCTAssertTrue(SubstitutionApply.isHidden("a=b & \(JavaPattern.nameSaying("well")) [0x01]", in: well))
    }

    /// A typing error in a sheet edited by hand would pass unseen.
    func testAnEntryForNoFileOrAFileTheStyleDoesNotHaveIsNamed() throws {
        let result = try SubstitutionApply(
            "- a=b [0x10]\n+ a=b [0x11]\n@@ pionts\n- c=d [0x10]\n+ c=d [0x11]\n"
        ).apply(to: files)
        XCTAssertEqual(result.applied, 0)
        XCTAssertEqual(result.missed, ["a=b [0x10]", "pionts: c=d [0x10]"])
        XCTAssertFalse(FileTools.exists(files.url("pionts")))
    }

    func testMissesAreNamedInTheOrderOfTheSheet() throws {
        for file in RuleFiles.drawing { try files.write("a=b [0x01]\n", to: file) }
        let order = ["polygons", "points", "lines", "points"]
        let sheet = order.enumerated().map { "@@ \($1)\n- x=\($0) [0x02]\n+ x=\($0) [0x03]\n" }.joined()
        XCTAssertEqual(
            try SubstitutionApply(sheet).apply(to: files).missed,
            order.enumerated().map { "\($1): x=\($0) [0x02]" }
        )
    }

    func testARuleThatOnlyEndsLikeTheEntryIsAnother() throws {
        let stock = "name=* & shop=car [0x10 resolution 24]\n"
        try files.write(stock, to: "points")
        let sheet = "@@ points\n- shop=car [0x10 resolution 24]\n+ shop=car [0x11 resolution 24]\n"
        XCTAssertEqual(try SubstitutionApply(sheet).apply(to: files).missed.count, 1)
        XCTAssertEqual(try read("points"), stock)
    }

    /// Also in a rule found by its condition, as the label is another here.
    func testTheTypesOfAMarkedSheetAreToldApart() throws {
        let mark = RuleReassignment.sheetMark
        try files.write("a=b [0x10 resolution 24]\nford=yes { name 'Brod' } [0x10 resolution 24]\n", to: "points")
        let sheet = """
            @@ points
            - a=b [0x10 resolution 24]
            + a=b [0x11 resolution 24 continue]
            + a=b [0x10 resolution 24]
            @@ points
            - ford=yes { name 'Ford' } [0x10 resolution 24]
            + ford=yes { name 'Ford' } [0x12 resolution 24]
            """
        XCTAssertEqual(try SubstitutionApply(sheet, marking: mark).apply(to: files).applied, 2)
        XCTAssertEqual(
            try read("points"),
            """
            a=b [0x11 resolution 24 continue]  \(mark)
            a=b [0x10 resolution 24]  \(mark)
            ford=yes { name 'Brod' } [0x12 resolution 24]  \(mark)

            """
        )
    }
}

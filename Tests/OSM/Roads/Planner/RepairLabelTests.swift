import XCTest

@testable import kmap

/// The name of a link, in both alphabets: what it crosses, the height if OSM has one, and the
/// length.
final class RepairLabelTests: XCTestCase {
    func testTheSignNamesWhatIsCrossedAndHowFar() {
        XCTAssertEqual(RepairLabel.sign("kerb", 1.5, .nan, "en"), "Kerb, 1.50 m long")
        XCTAssertEqual(RepairLabel.sign("kerb", 1.5, .nan, "ru"), "Бордюр, длина 1.50 м")
    }

    func testAHeightIsAddedWhenOSMKnowsOne() {
        XCTAssertEqual(
            RepairLabel.sign("retaining_wall", 2, 1.2, "en"),
            "Retaining wall 1.2 m high, 2.00 m long"
        )
        XCTAssertEqual(
            RepairLabel.sign("retaining_wall", 2, 1.2, "ru"),
            "Подпорная стенка высотой 1.2 м, длина 2.00 м"
        )
    }

    func testNoHeightMeansNoHeightInTheName() {
        XCTAssertFalse(RepairLabel.sign("fence", 1, .nan, "en").contains("high"))
        XCTAssertFalse(RepairLabel.sign("fence", 1, .nan, "ru").contains("высотой"))
    }

    func testAWordTheTableDoesNotHaveFallsBackToSomethingSayable() {
        // A barrier value that is not in the list has a generic word.
        XCTAssertEqual(RepairLabel.sign("something_new", 1, .nan, "en"), "Obstacle, 1.00 m long")
        XCTAssertEqual(RepairLabel.sign("something_new", 1, .nan, "ru"), "Преграда, длина 1.00 м")
    }

    func testAnUnknownLanguageReadsInEnglish() {
        XCTAssertEqual(RepairLabel.sign("kerb", 1, .nan, "de"), "Kerb, 1.00 m long")
    }

    func testTheLinkRepeatsTheSignSoEitherOneReadsTheSame() {
        // The link and the mark in its middle have the same words.
        let link = RepairLabel.link("kerb", 1.5, .nan, "en")
        XCTAssertEqual(link, "Repaired link (kerb, 1.50 m long)")
        XCTAssertTrue(link.contains("1.50 m long"))
    }

    func testTheLinkLowercasesTheFirstLetterInCyrillicToo() {
        // Only the word in the brackets is in lower case.
        XCTAssertEqual(
            RepairLabel.link("kerb", 1.5, .nan, "ru"),
            "Перемычка (достроена, бордюр, длина 1.50 м)"
        )
    }

    func testTheGroundsOwnReasonsAreNamedToo() {
        // Reasons from the DEM, not from a tag.
        XCTAssertEqual(RepairLabel.sign("drop", 3, .nan, "en"), "Drop in the ground, 3.00 m long")
        XCTAssertEqual(RepairLabel.sign("face", 3, .nan, "ru"), "Крутой склон, длина 3.00 м")
        XCTAssertEqual(RepairLabel.sign("ravine", 3, .nan, "ru"), "Овраг, длина 3.00 м")
    }

    func testEveryWordInOneAlphabetHasItsPairInTheOther() {
        // Without a translation it would be the generic word.
        let english = RepairLabel.sign("kerb", 1, .nan, "en")
        let russian = RepairLabel.sign("kerb", 1, .nan, "ru")
        XCTAssertNotEqual(english, russian)
        for word in [
            "kerb", "retaining_wall", "guard_rail", "ditch", "chain", "bollard",
            "block", "handrail", "jersey_barrier", "gate", "cliff", "ravine",
            "water", "river", "canal", "embankment", "pier", "breakwater",
            "drop", "face"
        ] {
            let ru = RepairLabel.sign(word, 1, .nan, "ru")
            XCTAssertFalse(ru.hasPrefix("Преграда"), "\(word) has no Russian word")
            let en = RepairLabel.sign(word, 1, .nan, "en")
            XCTAssertFalse(en.hasPrefix("Obstacle"), "\(word) has no English word")
        }
    }

    func testTheDistanceIsAlwaysTwoDecimalsSoTheNamesLineUp() {
        XCTAssertTrue(RepairLabel.sign("kerb", 0.5, .nan, "en").hasSuffix("0.50 m long"))
        XCTAssertTrue(RepairLabel.sign("kerb", 10, .nan, "en").hasSuffix("10.00 m long"))
    }
}

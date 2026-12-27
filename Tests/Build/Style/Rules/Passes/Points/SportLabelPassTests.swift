import XCTest

@testable import kmap

final class SportLabelPassTests: RuleTestCase {
    private let stock = "leisure=pitch {name '${name} (${sport})' | '${sport}'} [0x2c08 resolution 24]\n"

    func testASportIsSaidInWordsInTheLanguageOfTheMap() throws {
        let russian = try run(SportLabelPass(cyrillic: true), on: stock, in: "points")
        let word = try XCTUnwrap(WordList.rows(of: StyleAssets.russianSports).first { $0.key == "tennis" }).value
        XCTAssertTrue(russian.contains("sport=tennis { set kmap:sport='\(word)' }"), russian)
        XCTAssertTrue(
            russian.hasSuffix(
                "leisure=pitch {name '${name} (${kmap:sport})' | '${kmap:sport}'} [0x2c08 resolution 24]\n"
            )
        )

        XCTAssertLessThan(
            try XCTUnwrap(russian.range(of: "sport=* & kmap:sport!=*")).lowerBound,
            try XCTUnwrap(russian.range(of: "kmap:sport=${name} { delete kmap:sport }")).lowerBound
        )

        let latin = try run(SportLabelPass(cyrillic: false), on: stock, in: "points")
        XCTAssertFalse(hasCyrillic(latin))
        XCTAssertTrue(latin.contains("sport=* & kmap:sport!=* { set kmap:sport='${sport|subst:"))
    }

    func testAFileWithoutASportLabelIsLeftAlone() throws {
        XCTAssertEqual(try run(SportLabelPass(cyrillic: true), on: "a=b [0x01]", in: "lines"), "a=b [0x01]")
    }
}

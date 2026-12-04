import XCTest

@testable import kmap

final class WordListTests: XCTestCase {
    func testAValueRunsToTheEndOfItsLineAndCommentsAreLeftOut() {
        let rows = WordList.rows(of: "# a|b\n\n  sport=x;y|Word | more\nno bar\r\nc|d\n")
        XCTAssertEqual(rows.map(\.key), ["sport=x;y", "c"])
        XCTAssertEqual(rows.map(\.value), ["Word | more", "d"])
    }

    func testEveryLineOfTheAssetsIsARow() {
        for asset in [StyleAssets.russianLabels, StyleAssets.russianSports, StyleAssets.defaultNameTranslations] {
            let lines = asset.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            let rows = WordList.rows(of: asset)
            XCTAssertEqual(rows.count, lines.count)
            XCTAssertTrue(rows.allSatisfy { !$0.key.isEmpty && !$0.value.isEmpty })
            XCTAssertEqual(Set(rows.map(\.key)).count, rows.count, "a key twice")
        }
    }
}

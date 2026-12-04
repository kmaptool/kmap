import XCTest

@testable import kmap

final class DefaultNamePassTests: RuleTestCase {
    func testOnlyTheLabelsOfTheTableAreTranslatedAndEachIsCountedOnce() throws {
        let word = try XCTUnwrap(WordList.rows(of: StyleAssets.defaultNameTranslations).first)
        let rule = "a=b [0x10 resolution 24 default_name '\(word.key)']"
        for file in RuleFiles.drawing { try files.write("\(rule)\nc=d [0x11 default_name 'Not There']", to: file) }
        try DefaultNamePass().apply(to: files, log: log)
        for file in RuleFiles.drawing {
            XCTAssertEqual(
                try read(file),
                "a=b [0x10 resolution 24 default_name '\(word.value)']\nc=d [0x11 default_name 'Not There']"
            )
        }
        XCTAssertTrue(try XCTUnwrap(log.snapshot().first).text.contains("translated: 1 of "))
    }
}

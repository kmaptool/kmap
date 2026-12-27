import XCTest

@testable import kmap

final class DefaultNamePassTests: RuleTestCase {
    func testOnlyTheLabelsOfTheTableAreTranslatedAndEachIsCountedOnce() throws {
        let word = try XCTUnwrap(WordList.rows(of: StyleAssets.defaultNameTranslations).first)
        let rule = "a=b [0x10 resolution 24 default_name '\(word.key)']"
        for file in RuleFiles.drawing { try files.write("\(rule)\nc=d [0x11 default_name 'Not There']", to: file) }
        try DefaultNamePass(cyrillic: true).apply(to: files, log: log)
        for file in RuleFiles.drawing {
            let typed = try read(file).components(separatedBy: "\n").filter { $0.contains("[0x") }
            XCTAssertEqual(
                typed,
                ["a=b [0x10 resolution 24 default_name '\(word.value)']", "c=d [0x11 default_name 'Not There']"]
            )
        }
        XCTAssertTrue(try XCTUnwrap(log.snapshot().first).text.contains("translated: 1 of "))
    }

    /// mkgmap sets its own after `<finalize>`, where no description can follow it.
    func testALabelIsSetInFinalizeAfterTheNamesOfAThing() throws {
        let rule = "a=b & (c=d | e=f) {add g='h'} [0x10 resolution 24 default_name 'Word']"
        let text = try run(
            DefaultNamePass(cyrillic: false),
            on: "x=y [0x11]\n\(rule)\n<finalize>\nname=* {name '${name}'}\n",
            in: "points"
        )
        XCTAssertTrue(
            text.hasPrefix("x=y [0x11]\na=b & (c=d | e=f) { set kmap:default='Word' }\n\(rule)\n<finalize>"),
            text
        )
        XCTAssertTrue(text.hasSuffix("kmap:default=* { name '${kmap:default}' }\n"), text)
        XCTAssertEqual(try run(DefaultNamePass(cyrillic: false), on: "x=y [0x11]\n", in: "points"), "x=y [0x11]\n")
    }
}

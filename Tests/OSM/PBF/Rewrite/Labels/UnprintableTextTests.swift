import XCTest

@testable import kmap

final class UnprintableTextTests: XCTestCase {
    func testStressMarksAndEmojiLeaveTheName() {
        var tags = [
            ("name", "Михаи\u{301}л Барклай"), ("description", "Балтия \u{1F6CD}\u{FE0F} молл"),
            ("website", "http://x.ru/\u{1F600}"), ("name:ru", "Запо\u{301}лье")
        ]
        XCTAssertTrue(tags.contains { UnprintableText.isIn($0.1) })
        _ = UnprintableText.drop(from: &tags, keepingJoiners: false)
        XCTAssertEqual(tags.map(\.1), ["Михаил Барклай", "Балтия молл", "http://x.ru/\u{1F600}", "Заполье"])
        XCTAssertFalse(UnprintableText.isIn("Родник — «Святой»"))
        // Composed, not dropped.
        var short = [("name", "Белыи\u{306}")]
        XCTAssertTrue(UnprintableText.isIn(short[0].1))
        _ = UnprintableText.drop(from: &short, keepingJoiners: false)
        XCTAssertEqual(short[0].1, "Белый")
        var heart = [("name", "Я \u{2764}\u{FE0F} Керчь")]
        _ = UnprintableText.drop(from: &heart, keepingJoiners: false)
        XCTAssertEqual(heart[0].1, "Я Керчь")
        let persian = "\u{0645}\u{06CC}\u{200C}\u{0631}\u{200D}\u{0648}\u{0645}"
        var dropped = [("name", persian)]
        _ = UnprintableText.drop(from: &dropped, keepingJoiners: false)
        XCTAssertEqual(dropped[0].1, "\u{0645}\u{06CC}\u{0631}\u{0648}\u{0645}")
        var kept = [("name", persian)]
        _ = UnprintableText.drop(from: &kept, keepingJoiners: true)
        XCTAssertEqual(kept[0].1, persian)
        // Not the joiners left by an emoji.
        var family = [
            ("name", "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467} Family"),
            ("name:fa", "Caf\u{E9} \u{2764}\u{FE0F}\u{200D}\u{1F525}")
        ]
        _ = UnprintableText.drop(from: &family, keepingJoiners: true)
        XCTAssertEqual(family.map(\.1), ["Family", "Caf\u{E9}"])
    }

    func testEachKindOfCharacterIsFoundAlone() {
        for scalar in ["\u{0301}", "\u{200B}", "\u{FEFF}", "\u{20E3}", "\u{2665}", "\u{2B50}", "\u{1F600}", "\u{E0067}"]
        {
            XCTAssertTrue(UnprintableText.isIn("a" + scalar), "\(scalar.unicodeScalars.map(\.value))")
        }
    }

    func testOnlyTheTagsOfLabelsAreChanged() {
        var tags = ["name", "name:ru", "nameless", "brand", "website", "old_name:en"].map { ($0, "a\u{1F600}") }
        XCTAssertTrue(UnprintableText.drop(from: &tags, keepingJoiners: false))
        XCTAssertEqual(tags.filter { $0.1 == "a" }.map(\.0), ["name", "name:ru", "brand", "old_name:en"])
    }

    /// A letter and its mark as 1 scalar is another text in the file, though an equal String.
    func testAComposedTextIsAChange() {
        var tags = [("name", "Белыи\u{306}")]
        XCTAssertTrue(UnprintableText.drop(from: &tags, keepingJoiners: false))
        XCTAssertEqual(Array(tags[0].1.utf8), Array("Белый".utf8))
    }

    func testInvisibleCharactersAreDroppedButTheMarksOfTheArabicPage() {
        for scalar in ["\u{200E}", "\u{200F}", "\u{202A}", "\u{202E}", "\u{2060}", "\u{206F}", "\u{FE0E}", "\u{FE0F}"] {
            var tags = [("name", "Cafe" + scalar)]
            XCTAssertTrue(UnprintableText.drop(from: &tags, keepingJoiners: false))
            XCTAssertEqual(tags[0].1, "Cafe")
        }
        var tags = [("name", "\u{627}\u{644}\u{200F}\u{200B} 1\u{202C}")]
        XCTAssertTrue(UnprintableText.drop(from: &tags, keepingJoiners: true))
        XCTAssertEqual(Array(tags[0].1.unicodeScalars.map(\.value)), [0x627, 0x644, 0x200F, 0x20, 0x31])
    }

    func testAJoinerIsKeptBetweenLettersOnly() {
        for (text, kept) in [
            ("a\u{200C}b", "a\u{200C}b"), ("a\u{200D}\u{200C}b", "a\u{200D}b"), ("\u{200C}a\u{200C}", "a"),
            ("a\u{200D}\u{1F600}", "a"), ("a \u{200C}b", "a b")
        ] {
            var tags = [("name", text)]
            _ = UnprintableText.drop(from: &tags, keepingJoiners: true)
            XCTAssertEqual(Array(tags[0].1.unicodeScalars), Array(kept.unicodeScalars), kept)
        }
    }
}

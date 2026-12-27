import XCTest

@testable import kmap

final class StringTableTests: XCTestCase {
    func testWordsAreNumberedInTheOrderFirstAsked() {
        var table = StringTable()
        XCTAssertEqual(table.index("highway"), 1)
        XCTAssertEqual(table.index("residential"), 2)
        XCTAssertEqual(table.index("highway"), 1)
        XCTAssertEqual(table.index("name"), 3)
        XCTAssertEqual(table.words, ["", "highway", "residential", "name"])
    }

    func testAnEmptyTextTakesAnIndexOfItsOwn() {
        // Index 0 is reserved by the format.
        var table = StringTable()
        XCTAssertEqual(table.index("outer"), 1)
        XCTAssertEqual(table.index(""), 2)
        XCTAssertEqual(table.index(""), 2)
        XCTAssertEqual(table.words, ["", "outer", ""])
    }

    func testEverySpellingOfATextIsKept() {
        // Swift holds the 2 of each pair equal.
        let pairs = [
            ("caf\u{E9}", "cafe\u{301}"), ("K", "\u{212A}"), (";", "\u{37E}"),
            ("a\u{323}\u{307}", "a\u{307}\u{323}")
        ]
        var table = StringTable()
        for (at, (one, other)) in pairs.enumerated() {
            XCTAssertEqual(one, other)
            XCTAssertEqual(table.index(one), Int32(at * 2 + 1))
            XCTAssertEqual(table.index(other), Int32(at * 2 + 2))
            XCTAssertEqual(table.index(one), Int32(at * 2 + 1))
        }
        XCTAssertEqual(
            table.words.dropFirst().map { Array($0.utf8) },
            pairs.flatMap { [Array($0.utf8), Array($1.utf8)] }
        )
    }

    func testCyrillicAndASCIIWordsThatLookAlikeStayApart() {
        var table = StringTable()
        XCTAssertEqual(table.index("a"), 1)
        XCTAssertEqual(table.index("\u{430}"), 2)
        XCTAssertEqual(table.index("A"), 3)
        XCTAssertEqual(table.index("a "), 4)
    }

    func testTheTableAgreesWithADictionaryOnThousandsOfWords() {
        var table = StringTable()
        var seen: [[UInt8]: Int32] = [:]
        var words = [""]
        var seed: UInt64 = 88_172_645_463_325_252
        func next() -> UInt64 {
            seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
            return seed
        }
        let alphabet = Array("abcdeйцукенгшщ_:0123456789 é;K`\u{037E}\u{212A}\u{1FEF}")
        for _ in 0..<30_000 {
            let length = Int(next() % 6)
            let word = String((0..<length).map { _ in alphabet[Int(next() % UInt64(alphabet.count))] })
            let expected: Int32
            if let known = seen[Array(word.utf8)] {
                expected = known
            } else {
                words.append(word)
                expected = Int32(words.count - 1)
                seen[Array(word.utf8)] = expected
            }
            XCTAssertEqual(table.index(word), expected, "'\(word)'")
        }
        XCTAssertEqual(table.words.map { Array($0.utf8) }, words.map { Array($0.utf8) })
    }
}

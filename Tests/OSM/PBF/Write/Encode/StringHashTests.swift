import XCTest

@testable import kmap

final class StringHashTests: XCTestCase {
    func testTheTwinsAreEveryScalarEqualToAnASCIICharacter() {
        var found: [UInt32: UInt8] = [:]
        for value in UInt32(0x80)...0x10FFFF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            let text = String(scalar)
            let canonical = text.precomposedStringWithCanonicalMapping
            guard canonical.unicodeScalars.count == 1, let only = canonical.unicodeScalars.first, only.isASCII,
                text == canonical
            else { continue }
            found[value] = UInt8(only.value)
        }
        XCTAssertEqual(found, StringHash.asciiTwins)
    }

    func testEqualStringsHaveEqualHashes() {
        let words = [
            "", "a", "abc", "abcd", "highway", "maxspeed", "addr:housenumber", String(repeating: "x", count: 99)
        ]
        for word in words {
            XCTAssertEqual(StringHash.of(word), StringHash.of(String(decoding: Array(word.utf8), as: UTF8.self)))
        }
        XCTAssertEqual(Set(words.map(StringHash.of)).count, words.count)
        for (one, other) in [("caf\u{E9}", "cafe\u{301}"), ("K", "\u{212A}"), ("a;b", "a\u{37E}b")] {
            XCTAssertEqual(one, other)
            XCTAssertEqual(StringHash.of(one), StringHash.of(other))
        }
    }
}

import XCTest

@testable import kmap

final class StringHashTests: XCTestCase {
    func testTheSameBytesHaveTheSameHash() {
        let words = [
            "", "a", "abc", "abcd", "highway", "maxspeed", "addr:housenumber", String(repeating: "x", count: 99)
        ]
        for word in words {
            XCTAssertEqual(StringHash.of(word), StringHash.of(String(decoding: Array(word.utf8), as: UTF8.self)))
        }
        XCTAssertEqual(Set(words.map(StringHash.of)).count, words.count)
        XCTAssertNotEqual(StringHash.of("caf\u{E9}"), StringHash.of("cafe\u{301}"), "2 spellings")
    }
}

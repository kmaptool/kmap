import XCTest

@testable import kmap

final class BlockWordsTests: XCTestCase {
    private enum Word {
        case gate, height
    }

    private let known = KnownWords<Word>([("gate", .gate), ("height", .height), ("est_height", .height)])

    private func words(_ strings: [String]) -> BlockWords<Word> {
        BlockWords(known, in: block(strings).strings)
    }

    func testAWordHasItsKindInEveryCopy() {
        let words = words(["gate", "date", "est_height", "gates", "gate", "height", ""])
        XCTAssertEqual((0..<7).map { words[$0] }, [.gate, nil, .height, nil, .gate, .height, nil])
    }

    func testAnIndexOutsideTheStringsHasNoKind() {
        let words = words(["gate"])
        XCTAssertNil(words[-1])
        XCTAssertNil(words[1])
        XCTAssertNil(BlockWords<Word>()[0])
    }

    func testABlockHasOnlyItsWords() {
        XCTAssertTrue(words(["gate"]).contains(.gate))
        XCTAssertFalse(words(["gate"]).contains(.height))
    }

    func testNoWordsKnowNothing() {
        XCTAssertNil(BlockWords(KnownWords<Word>([]), in: block(["", "gate"]).strings)[0])
    }
}

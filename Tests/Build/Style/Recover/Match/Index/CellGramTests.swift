import XCTest

@testable import kmap

final class CellGramTests: XCTestCase {
    func testGramsNeedThreeVertices() {
        XCTAssertTrue(CellGram.grams(of: [1, 2]).isEmpty)
        XCTAssertEqual(CellGram.grams(of: [1, 2, 3, 4]).count, 2)
        XCTAssertNotEqual(CellGram.grams(of: [1, 2, 3]), CellGram.grams(of: [3, 2, 1]))
    }

    func testAnEdgeIsHashedApartFromTheTriples() {
        XCTAssertNotEqual(CellGram.edge(1, 2), CellGram.gram(1, 2, 3))
        XCTAssertEqual(CellGram.edge(1, 2), CellGram.edge(1, 2))
    }

    func testTheReversedGramsAreTheGramsOfTheReversedChain() {
        let chain: [UInt64] = [5, 9, 2, 7, 1]
        XCTAssertEqual(CellGram.gramsReversed(of: chain), CellGram.grams(of: Array(chain.reversed())))
        XCTAssertEqual(CellGram.gramsReversed(of: chain[1...]), CellGram.grams(of: Array(chain[1...].reversed())))
    }
}

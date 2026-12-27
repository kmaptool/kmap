import XCTest

@testable import kmap

final class NumberBondsTests: XCTestCase {
    func testAPictureGoesWithTheNumberOfTheSameObjects() {
        func rung(_ code: Int, _ count: Int) -> TheirRung {
            TheirRung(code: code, look: .picture, finest: 24, coarsest: 24, seen: Sighting(count: count))
        }
        func given(_ numbers: Set<Int>) -> RuledNumbers { RuledNumbers(numbers: numbers, own: nil, isCertain: true) }
        let bonds = NumberBonds([
            "hotel": [(given([1]), [rung(11, 80)]), (given([1, 2]), [rung(11, 20), rung(12, 20)])],
            "cafe": [(given([3, 2]), [rung(13, 80), rung(12, 80)])]
        ])
        XCTAssertGreaterThan(bonds.strength(1, 11), bonds.strength(1, 12))
        XCTAssertGreaterThan(bonds.strength(2, 12), bonds.strength(2, 11))
        XCTAssertEqual(bonds.strength(1, 13), 0)
        XCTAssertEqual(NumberBonds(["hotel": [(given([1]), [rung(11, 80)])]]).strength(1, 11), 1)
    }
}

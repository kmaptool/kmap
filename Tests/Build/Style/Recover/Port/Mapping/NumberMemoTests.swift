import XCTest

@testable import kmap

final class NumberMemoTests: PortTestCase {
    func testTheAnswerIsThatOfTheRules() throws {
        let rules = ObjectNumbers(
            directory: try folder(
                polygons: """
                    natural=water & area_size()>100 [0x3c resolution 18]
                    natural=water [0x41 resolution 22]
                    building=* & name=* [0x14 resolution 24]
                    building=* [0x13 resolution 24]
                    """
            )
        )
        var memo = NumberMemo(rules, .polygon)
        for (tags, area, number) in [
            (["building": "yes"], 200, 0x13), (["building": "yes", "source": "x"], 5, 0x13),
            (["building": "house", "name": "a"], 5, 0x14), (["building": "yes", "name": "b"], 5, 0x14),
            (["natural": "water"], 200, 0x3c), (["natural": "water"], 50, 0x41), (["natural": "water"], 300, 0x3c),
            (["shop": "books"], 5, nil), (["shop": "books"], 5, nil)
        ] as [([String: String], Double, Int?)] {
            XCTAssertEqual(memo.of(tags, area: area).numbers?.own, number, "\(tags) \(area)")
        }
    }
}

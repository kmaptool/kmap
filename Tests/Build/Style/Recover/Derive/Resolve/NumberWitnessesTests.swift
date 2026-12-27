import XCTest

@testable import kmap

final class NumberWitnessesTests: XCTestCase {
    private let enough = DeriveThresholds.fewestWitnesses

    func testTheObjectsOfTheNumberItselfGoFirst() {
        let witnesses = NumberWitnesses([
            "landuse=forest": [
                RuledNumbers(numbers: [0x50, 0x57], own: 0x57, isCertain: true): ["A30": seen(enough)],
                RuledNumbers(numbers: [0x50], own: 0x50, isCertain: true): ["A31": seen(enough + 1)]
            ]
        ])
        XCTAssertEqual(witnesses.of(0x57, .area), [0x30: enough])
        XCTAssertEqual(witnesses.of(0x50, .area), [0x31: enough + 1])
        XCTAssertEqual(witnesses.of(0x57, .line), [:])
    }

    func testTheOthersTellWhereItsOwnObjectsAreTooFew() {
        let witnesses = NumberWitnesses([
            "landuse=forest": [
                RuledNumbers(numbers: [0x50, 0x57], own: 0x57, isCertain: true): ["A30": seen(enough)],
                RuledNumbers(numbers: [0x50], own: 0x50, isCertain: true): ["A31": seen(enough - 1)]
            ]
        ])
        XCTAssertEqual(witnesses.of(0x50, .area), [0x30: enough])
    }

    func testTheSameObjectsAddUpOverTagsAndUncertainOnesDoNotCount() {
        let own = RuledNumbers(numbers: [0x50], own: nil, isCertain: true)
        let unsure = RuledNumbers(numbers: [0x50], own: nil, isCertain: false)
        let witnesses = NumberWitnesses([
            "landuse=forest": [own: ["A30": seen(enough - 1)], unsure: ["A31": seen(enough)]],
            "natural=wood": [own: ["A30": seen(1)]]
        ])
        XCTAssertEqual(witnesses.of(0x50, .area), [0x30: enough])
    }

    private func seen(_ count: Int) -> Sighting { Sighting(count: count) }
}

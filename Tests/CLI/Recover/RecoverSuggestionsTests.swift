import XCTest

@testable import kmap

final class RecoverSuggestionsTests: XCTestCase {
    func testExtractsAreBlamedOnlyWhereSomeAreHeld() {
        XCTAssertTrue(
            RecoverSuggestions.nothingToSuggest(held: true).contains("the downloaded extracts around this map")
        )
        XCTAssertTrue(RecoverSuggestions.nothingToSuggest(held: true).contains("--extract"))
        XCTAssertFalse(RecoverSuggestions.nothingToSuggest(held: false).contains("downloaded"))
        XCTAssertTrue(RecoverSuggestions.nothingToSuggest(held: false).contains("no downloadable region"))
    }

    func testTheRegionHoldingTheMostIsFirstAndEachIsOnce() {
        func stance(_ id: String, _ share: Double) -> RegionStance {
            let region = Region(id: id, name: id, parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
            return RegionStance(region: region, inside: 1, share: share, density: 1, drawn: 1, whole: share)
        }
        let made = RecoverSuggestions.suggested(
            of: [stance("b", 0.1), stance("d", 0), stance("a", 0.9), stance("c", 0.1), stance("a", 0.9)]
        )
        XCTAssertEqual(made.map(\.region.id), ["a", "b", "c", "d"])
    }
}

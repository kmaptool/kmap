import XCTest

@testable import kmap

final class RecoverSuggestionsTests: XCTestCase {
    func testExtractsAreBlamedOnlyWhereSomeAreHeld() {
        XCTAssertTrue(RecoverSuggestions.nothingToSuggest(held: true).contains("the extracts kmap holds"))
        XCTAssertTrue(RecoverSuggestions.nothingToSuggest(held: true).contains("--extract"))
        XCTAssertFalse(RecoverSuggestions.nothingToSuggest(held: false).contains("holds"))
        XCTAssertTrue(RecoverSuggestions.nothingToSuggest(held: false).contains("no region kmap can download"))
    }
}

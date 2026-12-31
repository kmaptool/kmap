import XCTest

@testable import kmap

final class ColourWordTests: XCTestCase {
    override func setUp() {
        super.setUp()
        let before = L10n.current
        addTeardownBlock { L10n.use(before) }
    }

    func testNoneIsAcceptedInEitherLanguage() {
        // The field shows the word in the current language, and a TYP file has "none", so both are
        // accepted.
        L10n.use(.ru)
        XCTAssertTrue(ColourWord.isNone("none"))
        XCTAssertTrue(ColourWord.isNone("  NONE "))
        XCTAssertTrue(ColourWord.isNone("нет"))
        XCTAssertFalse(ColourWord.isNone("#FF00FF"))

        L10n.use(.en)
        XCTAssertTrue(ColourWord.isNone("none"))
        XCTAssertFalse(ColourWord.isNone("#FF00FF"))
    }
}

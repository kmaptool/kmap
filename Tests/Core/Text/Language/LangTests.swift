import XCTest

@testable import kmap

final class LangTests: XCTestCase {
    func testTheSystemLanguageIsReadPastItsRegionAndPastWhatIsNotOffered() {
        XCTAssertEqual(Lang.fromSystem(["ru-RU"]), .ru)
        XCTAssertEqual(Lang.fromSystem(["ru_RU"]), .ru)
        XCTAssertEqual(Lang.fromSystem(["en"]), .en)
        // English when nothing matches.
        XCTAssertEqual(Lang.fromSystem(["fr-FR", "de-DE"]), .en)
        // The first that kmap has, not the first in the list.
        XCTAssertEqual(Lang.fromSystem(["fr-FR", "ru-RU", "en-GB"]), .ru)
        XCTAssertEqual(Lang.fromSystem([]), .en)
    }

    func testEveryLanguageNamesItselfInItself() {
        // Each name is in its own language.
        XCTAssertEqual(Lang.en.nativeName, "English")
        XCTAssertEqual(Lang.ru.nativeName, "Русский")
    }
}

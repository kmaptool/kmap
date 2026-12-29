import XCTest

@testable import kmap

final class L10nTests: XCTestCase {
    override func setUp() {
        super.setUp()
        let before = L10n.current
        addTeardownBlock { L10n.use(before) }
    }

    func testTheSystemDecidesOnlyWhenNothingIsStored() {
        // A choice in the file is not written again.
        let stored = L10n.resolve(stored: "en", system: ["ru-RU"])
        XCTAssertEqual(stored.language, .en)
        XCTAssertFalse(stored.store)

        let fresh = L10n.resolve(stored: "", system: ["ru-RU", "en-GB"])
        XCTAssertEqual(fresh.language, .ru)
        XCTAssertTrue(fresh.store, "a first run has to write down what it decided")
    }

    func testAStoredLanguageNoBuildUnderstandsFallsBackToTheSystem() {
        // From a version with more languages.
        let decision = L10n.resolve(stored: "de", system: ["ru-RU"])
        XCTAssertEqual(decision.language, .ru)
        XCTAssertTrue(decision.store)
    }

    /// The language is read and changed in different threads. For the thread sanitizer.
    func testTheLanguageSurvivesBeingReadWhileItIsBeingChanged() {
        let was = L10n.current
        defer { L10n.use(was) }

        let readers = expectation(description: "readers")
        readers.expectedFulfillmentCount = 8
        for _ in 0..<8 {
            DispatchQueue.global().async {
                for _ in 0..<2_000 {
                    let language = L10n.current
                    XCTAssertTrue(Lang.allCases.contains(language))
                    // As a screen does.
                    XCTAssertFalse(t("settings").isEmpty)
                }
                readers.fulfill()
            }
        }
        for i in 0..<200 { L10n.use(i % 2 == 0 ? .en : .ru) }
        wait(for: [readers], timeout: 30)
    }
}

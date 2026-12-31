import XCTest

@testable import kmap

/// The title and the keys on each screen are those of its `Page`.
final class PageTests: XCTestCase {
    private var ctx: AppContext!

    @MainActor
    override func setUp() async throws {
        ctx = AppContext()
    }

    @MainActor
    func testEveryScreenNamesItselfAndOffersKeys() async {
        let screens: [(String, Screen)] = [
            ("main menu", MainMenuScreen()), ("settings", SettingsScreen()),
            ("toolchain", ToolchainScreen()), ("profiles", ProfilesScreen()),
            ("styles", StyleListScreen()),
            ("library", LibraryScreen()),
            ("hide", HideScreen(hidden: [], onChange: { _ in }))
        ]
        for (name, screen) in screens {
            XCTAssertFalse(screen.page.name.isEmpty, "\(name) has no name")
            XCTAssertFalse(screen.page.keys.isEmpty, "\(name) offers no keys")
            XCTAssertEqual(screen.title, screen.page.title)
            XCTAssertEqual(screen.footerHints.count, screen.page.keys.count)
        }
    }

    /// The subject follows the name of the page in the same way everywhere. Without a subject there
    /// is no separator.
    func testTheSubjectIsJoinedTheSameWayEverywhere() {
        XCTAssertEqual(Page("styles").title, "styles")
        XCTAssertEqual(Page("styles", subject: "search").title, "styles · search")
        XCTAssertEqual(Page("styles", subject: nil).title, "styles")
        XCTAssertEqual(
            Page("styles", subject: "").title,
            "styles",
            "an empty subject is no subject, not a trailing dot"
        )
    }
}

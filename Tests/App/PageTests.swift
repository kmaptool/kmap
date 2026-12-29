import XCTest

@testable import kmap

/// Every screen declares one `Page`, and its title and keys are the ones the screen
/// itself reports.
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

    /// A subject is joined to the page's name the same way everywhere; an empty or absent
    /// subject leaves no separator behind.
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

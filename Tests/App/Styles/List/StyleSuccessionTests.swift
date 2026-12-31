import XCTest

@testable import kmap

@MainActor
final class StyleSuccessionTests: ScreenTestCase {
    private func style(_ id: String) -> MapStyle {
        MapStyle(
            id: id,
            name: id,
            summary: "",
            origin: .builtin,
            styleDirectory: nil,
            typURL: nil,
            familyID: 6324,
            productID: 1
        )
    }

    func testTheUsersOfAStyleGetAnother() async throws {
        let store = ctx.settings, kept = store.settings
        addTeardownBlock { @MainActor in store.update { $0 = kept } }
        var choices = BuildChoices()
        choices.styleID = "gone"
        store.update { settings in
            settings.defaultStyleID = "gone"
            settings.profiles = [BuildProfile(name: "a", choices: choices)]
        }
        let left = [style("first"), style("plain")]
        XCTAssertNil(StyleSuccession(of: style("unused"), among: left, in: store.settings))
        let none = try XCTUnwrap(StyleSuccession(of: style("gone"), among: [], in: store.settings))
        XCTAssertNil(none.next)
        XCTAssertTrue(none.message.contains(t("deleted %@ — nothing is left to be the default", "gone")))

        let succession = try XCTUnwrap(StyleSuccession(of: style("gone"), among: left, in: store.settings))
        XCTAssertTrue(succession.message.contains("plain"))
        StyleUse.move(from: style("gone"), to: try XCTUnwrap(succession.next).id, in: store)
        XCTAssertEqual(store.settings.defaultStyleID, "plain")
        XCTAssertEqual(store.settings.profiles.map(\.choices.styleID), ["plain"])
    }
}

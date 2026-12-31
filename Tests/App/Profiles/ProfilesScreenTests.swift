import XCTest

@testable import kmap

@MainActor
final class ProfilesScreenTests: ScreenTestCase {
    func testTheProfileListAdvertisesNoKeyThatDoesNothing() async {
        let settings = ctx.settings
        let profiles = settings.settings.profiles
        let last = settings.settings.lastProfileID
        addTeardownBlock { @MainActor in
            settings.update {
                $0.profiles = profiles; $0.lastProfileID = last
            }
        }
        settings.update {
            $0.profiles = [
                BuildProfile(id: "a", name: "Alpha"),
                BuildProfile(id: "b", name: "Beta")
            ]
            $0.lastProfileID = "a"
        }

        let opening = ProfilesScreen()
        drawn(opening)
        XCTAssertTrue(
            pushed(press(.enter, on: opening)) is ProfileEditScreen,
            "⏎ is advertised as \"open\" and must open something"
        )

        let making = ProfilesScreen()
        drawn(making)
        press(.char("n"), on: making)
        XCTAssertTrue(offers("cancel", making), "n should ask")
        type("Gamma", into: making)
        XCTAssertTrue(pushed(press(.enter, on: making)) is ProfileEditScreen, "n")
        XCTAssertNotNil(ProfileStore(settings).all.first { $0.name == "Gamma" })

        for key: Character in ["c", "r"] {
            let screen = ProfilesScreen()
            drawn(screen)
            press(.char(key), on: screen)
            XCTAssertTrue(offers("cancel", screen), "\(key) should ask for a name")
        }

        let deleting = ProfilesScreen()
        drawn(deleting)
        press(.char("d"), on: deleting)
        XCTAssertTrue(offers("keep it", deleting), "d should ask before deleting")

        let searching = ProfilesScreen()
        drawn(searching)
        press(.char("/"), on: searching)
        XCTAssertTrue(offers("clear", searching), "/")

        let choosing = ProfilesScreen()
        drawn(choosing)
        press(.down, on: choosing)
        press(.char("m"), on: choosing)
        XCTAssertNotEqual(ProfileStore(settings).current.id, "a")
    }

    func testTheProfileListReachesItsCommandsFromARussianLayout() async {
        let screen = ProfilesScreen()
        drawn(screen)
        press(.char("в"), on: screen)
        // A question, or a refusal for a single profile.
        XCTAssertTrue(offers("keep it", screen) || ProfileStore(ctx.settings).all.count == 1)
    }

    func testARefusalOfTheSettingsFileIsSaid() async throws {
        let other = ProfileStore(ctx.settings).add(named: "zz")
        ProfileStore(ctx.settings).use(other.id)
        try refuseSettings()
        let screen = ProfilesScreen()
        drawn(screen)
        for _ in 0..<2 {
            press(.char("m"), on: screen)
            XCTAssertTrue(screen.notice.isError)
        }
    }

    /// Deleted by another kmap. This copy of the settings still has it.
    func testAGoneProfileIsNeitherRenamedNorMadeCurrent() async throws {
        for keys: [KeyEvent] in [[.char("r"), .char("2"), .enter], [.char("m")], [.char("d"), .char("y")]] {
            let store = ProfileStore(ctx.settings), profile = store.add(named: "zz gone")
            let current = store.current.id, screen = ProfilesScreen()
            drawn(screen)
            screen.list.selected = try XCTUnwrap(store.all.firstIndex { $0.id == profile.id })
            XCTAssertTrue(ProfileStore(SettingsStore()).delete(profile.id))
            for key in keys { press(key, on: screen) }
            XCTAssertEqual(screen.notice.text, t("%@ is already gone — another kmap deleted it", "zz gone"))
            XCTAssertTrue(screen.notice.isError)
            XCTAssertNil(screen.profiles.first { $0.id == profile.id })
            XCTAssertEqual(ctx.settings.settings.lastProfileID, current)
        }
    }

    /// This copy of the settings still has it.
    func testTheCurrentProfileMayBeGoneToo() async throws {
        let store = ProfileStore(ctx.settings), profile = store.add(named: "zz current"), screen = ProfilesScreen()
        store.use(profile.id)
        drawn(screen)
        screen.list.selected = try XCTUnwrap(store.all.firstIndex { $0.id == profile.id })
        XCTAssertTrue(ProfileStore(SettingsStore()).delete(profile.id))
        press(.char("m"), on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNotEqual(ctx.settings.settings.lastProfileID, profile.id)
    }
}

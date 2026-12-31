import XCTest

@testable import kmap

@MainActor
final class SettingsScreenTests: ScreenTestCase {
    func testThePathFieldsOfferBrowsingWhereThereIsSomethingToBrowseWith() async {
        let settings = SettingsScreen()
        drawn(settings)
        press(.down, on: settings)  // off the language, onto output
        press(.enter, on: settings)  // into the field
        XCTAssertEqual(settings.footerHints.contains { $0.key == "^O" }, FilePicker.isAvailable)
        press(.esc, on: settings)
    }

    func testABrowseKeyIsNotOfferedWhereAPathIsNotWanted() async {
        let settings = SettingsScreen()
        drawn(settings)
        press(.enter, on: settings)  // opens the language list
        XCTAssertFalse(settings.footerHints.contains { $0.key == "^O" })
    }

    func testTheLanguageFieldOpensAListToPickFrom() async {
        let was = L10n.current
        let stored = ctx.settings.settings.uiLanguage
        let settings = ctx.settings
        addTeardownBlock { @MainActor in
            settings.update { $0.uiLanguage = stored }
            L10n.use(was)
        }

        let screen = SettingsScreen()
        drawn(screen)
        XCTAssertFalse(offers("choose", screen))

        press(.enter, on: screen)
        XCTAssertTrue(offers("choose", screen), "⏎ on the language should open the list")

        press(.down, on: screen)
        press(.esc, on: screen)
        XCTAssertEqual(L10n.current, was)
        XCTAssertFalse(offers("choose", screen))

        press(.enter, on: screen)
        press(.down, on: screen)
        press(.enter, on: screen)
        XCTAssertNotEqual(L10n.current, was)
        XCTAssertEqual(
            ctx.settings.settings.uiLanguage,
            L10n.current.rawValue,
            "a language chosen has to survive the next launch"
        )
    }

    func testTheOpenLanguageListIsOnScreen() async {
        let was = L10n.current
        let stored = ctx.settings.settings.uiLanguage
        let settings = ctx.settings
        addTeardownBlock { @MainActor in
            settings.update { $0.uiLanguage = stored }
            L10n.use(was)
        }
        L10n.use(.en, in: ctx.settings)

        let screen = SettingsScreen()
        drawn(screen)
        press(.enter, on: screen)

        let surface = Surface()
        surface.resize(110, 40)
        surface.clear(ctx.theme.base)
        let rect = Rect(x: 2, y: 2, w: 106, h: 36)
        screen.render(into: surface, rect: rect, ctx: ctx)
        screen.renderOverlay(into: surface, rect: rect, ctx: ctx)
        let drawn = surface.compose()
        for language in Lang.allCases {
            XCTAssertTrue(
                drawn.contains(language.nativeName),
                "\(language.nativeName) has to be in the open list"
            )
        }
    }

    func testARefusedChangeIsNotSaidToBeSaved() async throws {
        let was = L10n.current
        defer { L10n.use(was) }
        try refuseSettings()
        let screen = SettingsScreen()
        drawn(screen)
        press(.enter, .enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNotEqual(screen.notice.text, t("saved"))
    }

    func testEscKeepsTheSavedFolder() async {
        let screen = SettingsScreen(), was = ctx.settings.settings.outputDirectory
        drawn(screen)
        press(.down, .enter, .char("x"), .esc, on: screen)
        XCTAssertNil(screen.editing)
        XCTAssertEqual(ctx.settings.settings.outputDirectory, was)
    }

    /// The search launches programs, so a frame shows only the result of the probe.
    func testThePathsAreThoseOfTheProbe() async {
        let probes = Locked(0)
        ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil })) {
            probes.withLock { $0 += 1 }
            var java = ToolsFixture.tool(.java, isReady: true)
            java.path = "/found/java"
            return [java]
        }
        let kept = ctx.settings.settings
        addTeardownBlock { @MainActor [ctx] in ctx.settings.update { $0 = kept } }
        let value = SettingsValue(ctx: ctx)
        XCTAssertEqual(value.text(.javaBinary), t("looking…"))
        let screen = SettingsScreen()
        drawn(screen)
        await expectSettled(within: 30) { self.ctx.tools.isKnown }
        XCTAssertEqual(value.text(.javaBinary), "/found/java")
        XCTAssertEqual(value.text(.mkgmapJar), t("not found"))

        moveDown(screen, by: SettingsField.allCases.firstIndex(of: .javaBinary) ?? 0)
        press(.enter, .paste("/new/java"), .enter, on: screen)
        XCTAssertEqual(ctx.settings.settings.javaBinary, "/new/java")
        await expectSettled(within: 30) { probes.withLock { $0 } == 2 && !self.ctx.tools.isOutOfDate }
        press(.enter, on: screen)
        for _ in "/new/java" { press(.backspace, on: screen) }
        press(.enter, on: screen)
        XCTAssertEqual(ctx.settings.settings.javaBinary, "")
        XCTAssertEqual(value.text(.javaBinary), t("looking…"), "not the one before")
        await expectSettled(within: 30) { value.text(.javaBinary) == "/found/java" }
    }
}

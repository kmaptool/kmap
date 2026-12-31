import XCTest

@testable import kmap

@MainActor
final class StyleListScreenTests: LibraryStyleTestCase {
    func testEnterOpensAStyleFromTheList() async throws {
        let screen = list()
        let route = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(
            pushed(route) is StyleDetailScreen,
            "Enter is advertised as \"open\" and must open something"
        )
    }

    func testTheStylesListAdvertisesNoKeyThatDoesNothing() async throws {
        // Each on a new screen, so that 1 does not mask another.
        XCTAssertTrue(pushed(press(.char("i"), on: list())) is ImportTypScreen, "i")
        XCTAssertTrue(
            pushed(press(.char("n"), on: list()))
                is StyleDetailScreen,
            "n creates a style and opens it"
        )

        let searching = list()
        press(.char("/"), on: searching)
        XCTAssertTrue(offers("clear", searching), "/ should start a search")

        let deleting = list()
        selectOwnStyle(in: deleting)
        press(.char("d"), on: deleting)
        XCTAssertTrue(offers("keep it", deleting), "d should ask before deleting")

        let renaming = list()
        selectOwnStyle(in: renaming)
        press(.char("r"), on: renaming)
        XCTAssertTrue(offers("cancel", renaming), "r should start a rename")
    }

    func testCopyingAStyleLeavesTheOriginalAlone() async throws {
        let screen = list()
        let before = Set(TypLibrary.contents())
        selectLibraryStyle(screen)
        press(.char("c"), on: screen)

        let added = Set(TypLibrary.contents()).subtracting(before)
        XCTAssertEqual(added.count, 1, "a copy is one more entry, not one changed entry")
        XCTAssertTrue(
            added.first?.lastPathComponent.hasPrefix("zz-screen") == true,
            "and it is a copy of this test's own style: \(added)"
        )
        XCTAssertTrue(FileTools.exists(library), "the style it was copied from is there")
    }

    func testRestoringAsksBeforeItRewritesAnything() async throws {
        let imported = try importedStyle()
        let file = try XCTUnwrap(imported.typURL)
        let asImported = try String(contentsOf: file, encoding: .utf8)
        try (asImported + "\n; edited since\n").write(
            to: file,
            atomically: true,
            encoding: .utf8
        )

        let screen = StyleListScreen()
        selectLibraryStyle(screen, named: imported.name)
        press(.char("o"), on: screen)

        XCTAssertTrue(screen.footerHints.contains { $0.key == "←→" }, "o should ask first")
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("edited since"))

        press(.enter, on: screen)
        XCTAssertTrue(
            try String(contentsOf: file, encoding: .utf8).contains("edited since"),
            "leaning on Enter must not overwrite somebody's work"
        )

        press(.char("o"), on: screen)
        press(.right, on: screen)
        press(.enter, on: screen)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("edited since"))
    }

    func testRestoringSaysSoWhereThereIsNothingKeptToGoBackTo() async throws {
        XCTAssertNil(TypKeptFiles.original(of: library))

        let screen = StyleListScreen()
        selectLibraryStyle(screen)
        press(.char("o"), on: screen)

        XCTAssertFalse(screen.footerHints.contains { $0.key == "←→" }, "there is nothing to ask about")

        let surface = Surface()
        surface.resize(110, 40)
        surface.clear(ctx.theme.base)
        screen.render(into: surface, rect: Rect(x: 2, y: 2, w: 106, h: 36), ctx: ctx)
        XCTAssertTrue(
            surface.compose().contains(
                t(
                    "this style has no original kept — nothing"
                        + " was imported to go back to"
                )
            )
        )
    }

    func testTheStylesListReachesItsCommandsFromARussianLayout() async {
        let screen = list()
        XCTAssertTrue(pushed(press(.char("ш"), on: screen)) is ImportTypScreen)
    }

    private func list() -> StyleListScreen {
        let screen = StyleListScreen()
        drawn(screen)
        return screen
    }

    private func selectLibraryStyle(_ screen: StyleListScreen, named name: String? = nil) {
        drawn(screen)
        press(.char("/"), on: screen)
        for c in name ?? style.name { _ = screen.handle(.char(c), ctx: ctx) }
        press(.enter, on: screen)
        drawn(screen)
    }

    /// Only an import keeps the original binary.
    private func importedStyle() throws -> MapStyle {
        var bytes = [UInt8](repeating: 0, count: 0x60)
        bytes[0] = 0x5B
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        bytes[0x2F] = 0x2A  // family 42
        bytes[0x31] = 0x01
        let source = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("zz-keys-import-\(UUID().uuidString.prefix(6)).typ")
        try FileTools.write(Data(bytes), to: source)
        addTeardownBlock { try? FileManager.default.removeItem(at: source) }

        let taken = try TypImport.take(at: source)
        return try XCTUnwrap(StyleCatalog.libraryStyle(at: taken.url))
    }

    private func selectOwnStyle(in screen: StyleListScreen) {
        let styles = ctx.styles.availableStyles()
        // The temporary folder is behind a symlink.
        let wanted = library.resolvingSymlinksInPath()
        guard
            let index = styles.firstIndex(where: {
                $0.typURL?.resolvingSymlinksInPath() == wanted
            })
        else { return XCTFail("the adopted style is not in the list") }
        moveDown(screen, by: index)
    }

    /// The files are changed, but the settings have the old style.
    func testARefusalOfTheSettingsFileIsSaid() async throws {
        let screen = StyleListScreen()
        selectLibraryStyle(screen)
        ctx.settings.update { $0.defaultStyleID = style.id }
        try refuseSettings()
        press(.char("m"), on: screen)
        XCTAssertTrue(screen.notice.isError)

        press(.char("r"), .char("2"), .enter, on: screen)
        XCTAssertFalse(FileTools.exists(library))
        XCTAssertTrue(screen.notice.isError)
        XCTAssertNotNil(screen.styles.first { $0.id == ctx.settings.settings.defaultStyleID })

        press(.char("d"), .char("y"), on: screen)
        XCTAssertNil(screen.deleting)
        XCTAssertTrue(screen.notice.isError)
    }

    func testTheDeletionOfAnUnusedStyleIsSaid() async throws {
        let screen = StyleListScreen()
        selectLibraryStyle(screen)
        press(.char("d"), .char("y"), on: screen)
        XCTAssertFalse(FileTools.exists(library))
        XCTAssertEqual(screen.notice.text, t("deleted %@", style.name))
        XCTAssertFalse(screen.notice.isError)
    }

    func testANoKeepsTheStyle() async throws {
        for key in [KeyEvent.char("n"), .esc] {
            let screen = StyleListScreen()
            selectLibraryStyle(screen)
            press(.char("d"), key, on: screen)
            XCTAssertNil(screen.deleting)
            XCTAssertTrue(FileTools.exists(library))
        }
    }

    /// A build with the old settings would have no style.
    func testTheDefaultAndTheProfilesLeaveADeletedStyle() async throws {
        let kept = ctx.settings.settings
        addTeardownBlock { @MainActor [ctx] in ctx.settings.update { $0 = kept } }
        var choices = BuildChoices()
        choices.styleID = style.id
        ctx.settings.update { settings in
            settings.defaultStyleID = style.id
            settings.profiles = [BuildProfile(name: "mine", choices: choices)]
        }
        let screen = StyleListScreen()
        selectLibraryStyle(screen)
        press(.char("d"), .char("y"), on: screen)
        XCTAssertFalse(FileTools.exists(library))
        let settings = ctx.settings.settings
        XCTAssertNotNil(screen.styles.first { $0.id == settings.defaultStyleID })
        XCTAssertEqual(settings.profiles.map(\.choices.styleID), [settings.defaultStyleID])
    }

    func testAStyleThatIsGoneIsNotMadeTheDefault() async throws {
        let screen = StyleListScreen(), was = ctx.settings.settings.defaultStyleID
        selectLibraryStyle(screen)
        FileTools.removeIfPresent(library)
        press(.char("m"), on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertEqual(ctx.settings.settings.defaultStyleID, was)
    }

    /// Over the summary, where the list fills the screen.
    func testTheTypedNameIsAloneInItsRow() async throws {
        let screen = StyleListScreen()
        selectLibraryStyle(screen)
        press(.char("r"), on: screen)
        let row = drawn(screen, width: 50, height: 16).split(separator: "\n").last { $0.contains(t("rename to")) }
        XCTAssertEqual(row?.trimmingCharacters(in: .whitespaces).hasSuffix(drawnCursor), true, String(row ?? ""))
    }

    func testTheSearchReadsTheSummaryAsShown() async throws {
        let was = L10n.current
        defer { L10n.use(was) }
        L10n.use(.ru)
        let screen = StyleListScreen()
        drawn(screen)
        press(.char("/"), .paste("горизонтали"), on: screen)
        XCTAssertEqual(screen.matching.map(\.id), ["liberty-topo"])
    }
}

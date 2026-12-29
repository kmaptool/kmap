import XCTest

@testable import kmap

/// Every test is `async`, as the test list on Linux cannot name a synchronous main-actor method.
@MainActor
final class ScreenKeysTests: XCTestCase {
    private var library: URL!
    private var style: MapStyle!
    private var ctx: AppContext!

    override func setUpWithError() throws {
        // `setUp` is nonisolated on Linux.
        try MainActor.assumeIsolated {
            ctx = AppContext(packs: PackNewsCheck(packs: [], ask: { _ in nil }))

            let originals = TypKeptFiles.originalsDirectory()
            let before = Set(
                (TypLibrary.contents() + TypLibrary.contents(in: originals))
                    .map(\.lastPathComponent)
            )
            addTeardownBlock {
                for url in TypLibrary.contents() + TypLibrary.contents(in: originals)
                where !before.contains(url.lastPathComponent) {
                    try? FileManager.default.removeItem(at: url)
                }
            }

            library = try TypLibrary.adopt(
                source: TypFixture.source,
                named: "zz-screen-keys-\(UUID().uuidString.prefix(8))"
            )
            style = try XCTUnwrap(StyleCatalog.libraryStyle(at: library))
        }
    }

    func testEnterOpensAStyleFromTheList() async throws {
        let screen = StyleListScreen()
        settle(screen)
        let route = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(
            pushed(route) is StyleDetailScreen,
            "Enter is advertised as \"open\" and must open something"
        )
    }

    func testTheStylesListAdvertisesNoKeyThatDoesNothing() async throws {
        let screen = StyleListScreen()
        settle(screen)

        // Each on a new screen, so that 1 does not mask another.
        XCTAssertTrue(
            pushed(StyleListScreen().alsoSettled(self).handle(.char("i"), ctx: ctx))
                is ImportTypScreen,
            "i"
        )
        XCTAssertTrue(
            pushed(StyleListScreen().alsoSettled(self).handle(.char("n"), ctx: ctx))
                is StyleDetailScreen,
            "n creates a style and opens it"
        )

        let searching = StyleListScreen().alsoSettled(self)
        _ = searching.handle(.char("/"), ctx: ctx)
        XCTAssertTrue(
            searching.footerHints.contains { $0.label == "clear" },
            "/ should start a search"
        )

        let deleting = StyleListScreen().alsoSettled(self)
        selectOwnStyle(in: deleting)
        _ = deleting.handle(.char("d"), ctx: ctx)
        XCTAssertTrue(
            deleting.footerHints.contains { $0.label == "keep it" },
            "d should ask before deleting"
        )

        let renaming = StyleListScreen().alsoSettled(self)
        selectOwnStyle(in: renaming)
        _ = renaming.handle(.char("r"), ctx: ctx)
        XCTAssertTrue(
            renaming.footerHints.contains { $0.label == "cancel" },
            "r should start a rename"
        )
    }

    func testCopyingAStyleLeavesTheOriginalAlone() async throws {
        let screen = StyleListScreen()
        settle(screen)
        let before = Set(TypLibrary.contents())
        selectLibraryStyle(screen)
        _ = screen.handle(.char("c"), ctx: ctx)

        let added = Set(TypLibrary.contents()).subtracting(before)
        XCTAssertEqual(added.count, 1, "a copy is one more entry, not one changed entry")
        XCTAssertTrue(
            added.first?.lastPathComponent.hasPrefix("zz-screen-keys") == true,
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
        _ = screen.handle(.char("o"), ctx: ctx)

        XCTAssertTrue(screen.footerHints.contains { $0.key == "←→" }, "o should ask first")
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("edited since"))

        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(
            try String(contentsOf: file, encoding: .utf8).contains("edited since"),
            "leaning on Enter must not overwrite somebody's work"
        )

        _ = screen.handle(.char("o"), ctx: ctx)
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("edited since"))
    }

    func testRestoringSaysSoWhereThereIsNothingKeptToGoBackTo() async throws {
        XCTAssertNil(TypKeptFiles.original(of: library))

        let screen = StyleListScreen()
        selectLibraryStyle(screen)
        _ = screen.handle(.char("o"), ctx: ctx)

        XCTAssertFalse(
            screen.footerHints.contains { $0.key == "←→" },
            "there is nothing to ask about"
        )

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
        let screen = StyleListScreen().alsoSettled(self)
        XCTAssertTrue(pushed(screen.handle(.char("ш"), ctx: ctx)) is ImportTypScreen)
    }

    func testEnterOpensATypeThatHasASection() async throws {
        let document = StyleDocument.load(style)
        _ = try XCTUnwrap(
            document.rows(.polygon).first { $0.isStyled },
            "the fixture must style at least one polygon"
        )

        // The screen folds runs of codes, so its rows differ from those of the document.
        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        settle(screen)
        var opened = false
        for _ in 0..<300 {
            if pushed(screen.handle(.enter, ctx: ctx)) is TypeEditScreen {
                opened = true
                break
            }
            _ = screen.handle(.down, ctx: ctx)
        }
        XCTAssertTrue(opened, "some styled polygon should open the editor")
    }

    func testReassignOnAFreeCodeAsksWhichFeatureToBindThere() async throws {
        let document = StyleDocument.load(style)
        let rows = document.rows(.polygon)
        let free = try XCTUnwrap(
            rows.last { !$0.isEmitted && !$0.isStyled },
            "the polygon space always has free codes"
        )
        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        settle(screen)
        _ = free
        // `x` on a fold unfolds it first.
        var opened: Screen?
        for _ in 0..<5 {
            _ = screen.handle(.end, ctx: ctx)
            if let p = pushed(screen.handle(.char("x"), ctx: ctx)) { opened = p; break }
        }
        XCTAssertTrue(opened is ReassignScreen)
    }

    func testEnterOnAnUnstyledTypeSaysToAddASectionInstead() async throws {
        // The types missing in the TYP are found by the rules.
        _ = try await RealBaseStyle.directory()
        let document = StyleDocument.load(style)
        let rows = document.rows(.polygon)
        let index = try XCTUnwrap(
            rows.firstIndex { !$0.isStyled },
            "the rule set must emit something this TYP misses"
        )

        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        settle(screen)
        select(screen, steps: index)
        XCTAssertNil(pushed(screen.handle(.enter, ctx: ctx)))
    }

    func testTheBrowserAdvertisesNoKeyThatDoesNothing() async throws {
        let document = StyleDocument.load(style)

        let searching = TypeBrowserScreen(document: document, kind: .polygon)
        settle(searching)
        _ = searching.handle(.char("/"), ctx: ctx)
        XCTAssertTrue(searching.footerHints.contains { $0.label == "clear" }, "/")

        let preview = TypeBrowserScreen(document: document, kind: .polygon)
        settle(preview)
        let closed = preview.footerHints.first { $0.key == "p" }?.label
        _ = preview.handle(.char("p"), ctx: ctx)
        XCTAssertNotEqual(
            preview.footerHints.first { $0.key == "p" }?.label,
            closed,
            "p should open and close the preview"
        )

        let language = TypeBrowserScreen(document: document, kind: .polygon)
        settle(language)
        let before = language.footerHints.first { $0.key == "l" }?.label
        _ = language.handle(.char("l"), ctx: ctx)
        XCTAssertNotEqual(
            language.footerHints.first { $0.key == "l" }?.label,
            before,
            "l should swap the language"
        )

        let reassign = TypeBrowserScreen(document: document, kind: .polygon)
        settle(reassign)
        if document.rules != nil {
            let route = reassign.handle(.char("x"), ctx: ctx)
            XCTAssertTrue(
                pushed(route) is ReassignScreen || pushed(route) == nil,
                "x should either open the reassign screen or refuse with a reason"
            )
        }
    }

    func testDeletingASectionAsksFirstAndThenTakesItOut() async throws {
        let document = StyleDocument.load(style)
        let rows = document.rows(.polygon)
        let index = try XCTUnwrap(rows.firstIndex { $0.code == 0x16 && $0.isStyled })
        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        settle(screen)
        select(screen, steps: index)

        _ = screen.handle(.char("d"), ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.contains { $0.key == "←→" && $0.label == "choose" },
            "a question is open"
        )
        XCTAssertNotNil(
            TypSource.parse(try String(contentsOf: library, encoding: .utf8))
                .section(.polygon, 0x16),
            "nothing goes before the answer"
        )

        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertNotNil(
            TypSource.parse(try String(contentsOf: library, encoding: .utf8))
                .section(.polygon, 0x16),
            "cancelled is cancelled"
        )

        _ = screen.handle(.char("d"), ctx: ctx)
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        let after = TypSource.parse(try String(contentsOf: library, encoding: .utf8))
        XCTAssertNil(after.section(.polygon, 0x16))
        XCTAssertFalse(
            after.drawOrder.contains { $0.code == 0x16 },
            "a polygon's draw-order entry goes with its section"
        )
        XCTAssertEqual(after.drawOrder.map(\.code), [0x4b, 0x51])
    }

    func testTheArrowsMoveAPolygonBetweenLevels() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        XCTAssertEqual(screen.rows[safe: 1], .polygon(code: 0x4b, level: 1))

        _ = screen.handle(.right, ctx: ctx)
        var order = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 2)
        XCTAssertEqual(
            order.map(\.code),
            [0x16, 0x51, 0x4b],
            "it joins its new level after the others there"
        )

        _ = screen.handle(.right, ctx: ctx)
        order = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 3)

        _ = screen.handle(.right, ctx: ctx)
        order = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 3)

        _ = screen.handle(.left, ctx: ctx)
        _ = screen.handle(.left, ctx: ctx)
        _ = screen.handle(.left, ctx: ctx)
        order = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 1, "and nothing under 1")
    }

    func testAPageUpAtTheTopStaysThere() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 1))
        _ = screen.handle(.pageUp, ctx: ctx)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 1))
    }

    func testATypedLevelMovesThePolygonStraightThere() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(screen.footerHints.contains { $0.label == "move it there" })
        for c in "2" { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        let order = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4b }?.level, 2)

        _ = screen.handle(.enter, ctx: ctx)
        for c in "9" { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        let again = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(again.first { $0.code == 0x4b }?.level, 2, "9 is out of the table")
    }

    func testAForgottenPolygonIsListedFirstAndTheArrowPutsItIn() async throws {
        let source = TypSource.parse(try String(contentsOf: library, encoding: .utf8))
        try TypLibrary.save(
            try TypSectionEdit.addSection(in: source, kind: .polygon, code: 0x4d),
            to: library
        )
        let text = try String(contentsOf: library, encoding: .utf8)
            .replacingOccurrences(of: "; added by kmap\nType=0x4d,2\n", with: "")
        try TypLibrary.save(text, to: library)
        XCTAssertEqual(StyleDocument.load(style).polygonsNeverDrawn, [0x4d])

        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        XCTAssertEqual(screen.rows[safe: 1], .polygon(code: 0x4d, level: nil))
        _ = screen.handle(.right, ctx: ctx)
        let order = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(order.first { $0.code == 0x4d }?.level, 1)
        XCTAssertEqual(StyleDocument.load(style).polygonsNeverDrawn, [])
    }

    func testTheArrowsMoveBetweenPointsLinesAndPolygons() async {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .point)
        settle(screen)
        XCTAssertTrue(screen.title.contains("point"))
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertTrue(screen.title.contains("line"), screen.title)
        _ = screen.handle(.left, ctx: ctx)
        XCTAssertTrue(screen.title.contains("point"), screen.title)
    }

    func testThePathFieldsOfferBrowsingWhereThereIsSomethingToBrowseWith() async {
        let importer = ImportTypScreen()
        settle(importer)
        _ = importer.handle(.tab, ctx: ctx)  // into path mode
        XCTAssertEqual(
            importer.footerHints.contains { $0.key == "^O" },
            FilePicker.isAvailable
        )

        let settings = SettingsScreen()
        settle(settings)
        _ = settings.handle(.down, ctx: ctx)  // off the language, onto output
        _ = settings.handle(.enter, ctx: ctx)  // into the field
        XCTAssertEqual(
            settings.footerHints.contains { $0.key == "^O" },
            FilePicker.isAvailable
        )
        _ = settings.handle(.esc, ctx: ctx)
    }

    func testABrowseKeyIsNotOfferedWhereAPathIsNotWanted() async {
        let settings = SettingsScreen()
        settle(settings)
        _ = settings.handle(.enter, ctx: ctx)  // opens the language list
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
        settle(screen)
        XCTAssertFalse(screen.footerHints.contains { $0.label == "choose" })

        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.contains { $0.label == "choose" },
            "⏎ on the language should open the list"
        )

        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertEqual(L10n.current, was)
        XCTAssertFalse(screen.footerHints.contains { $0.label == "choose" })

        _ = screen.handle(.enter, ctx: ctx)
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNotEqual(L10n.current, was)
        XCTAssertEqual(
            ctx.settings.settings.uiLanguage,
            L10n.current.rawValue,
            "a language chosen has to survive the next launch"
        )
    }

    func testTheNumericSettingsOpenTheSameListAsTheLanguage() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }

        let screen = SettingsScreen()
        settle(screen)
        var steps = 0
        while steps < 12 {
            _ = screen.handle(.enter, ctx: ctx)
            if screen.footerHints.contains(where: { $0.label == "choose" }) { break }
            _ = screen.handle(.esc, ctx: ctx)
            _ = screen.handle(.down, ctx: ctx)
            steps += 1
        }
        _ = screen.handle(.esc, ctx: ctx)

        for field in [
            SettingsField.connections, .toolchainUpdates, .heap,
            .maxNodes, .keepWork
        ] {
            XCTAssertNotNil(
                SettingsValues(screen: SettingsScreen()).dropdown(field, ctx),
                "\(field) should offer a list"
            )
        }
        XCTAssertNil(SettingsValues(screen: SettingsScreen()).dropdown(.output, ctx))
        XCTAssertNil(SettingsValues(screen: SettingsScreen()).dropdown(.mkgmapJar, ctx))
    }

    func testUpdatingSomethingThatIsNotADataPackSaysSo() async {
        let screen = knownToolchain()
        guard let mkgmap = ctx.tools.firstIndex(where: { $0.id == .mkgmap }) else {
            return XCTFail("the toolchain list always names mkgmap")
        }
        select(screen, steps: mkgmap)
        _ = screen.handle(.char("u"), ctx: ctx)
        XCTAssertEqual(screen.installs.message, t("%@ is not something kmap updates", "mkgmap"))
    }

    func testUpdatingAPackWithNoNewsFetchesNothing() async throws {
        try installFakeSeaPack()
        let screen = knownToolchain()
        await expectSettled { self.ctx.packs.isDone }
        let row = try XCTUnwrap(ctx.tools.firstIndex { $0.id == .sea })
        select(screen, steps: row)
        _ = screen.handle(.char("u"), ctx: ctx)
        XCTAssertTrue(screen.installs.queue.running.isEmpty, "nothing to fetch")
        XCTAssertEqual(
            screen.installs.message,
            t(
                "%@ is already the published one",
                ctx.tools[row].name
            )
        )
    }

    func testUpdatingAPackWithNewsStartsTheFetch() async throws {
        try installFakeSeaPack()
        let news = DataPackNews(size: 343_858_019, lastModified: nil, published: Date())
        ctx = AppContext(packs: PackNewsCheck(ask: { $0.id == .sea ? news : nil }))
        _ = knownToolchain()
        await expectSettled { self.ctx.packs.isDone }
        let row = try XCTUnwrap(ctx.tools.firstIndex { $0.id == .sea })
        // The key itself would fetch 344 MB.
        XCTAssertEqual(ToolUpdateAction(for: ctx.tools[row], ctx), .fetch)
    }

    func testChoosingFromTheListSetsTheValue() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }

        settings.update { $0.maxNodesPerTile = SettingsValues.nodeChoices[0] }
        let screen = SettingsValues(screen: SettingsScreen())
        XCTAssertEqual(
            screen.dropdown(.maxNodes, ctx)?.at,
            0,
            "the list opens on the value in force"
        )
        screen.choose(.maxNodes, at: 3, ctx)
        XCTAssertEqual(ctx.settings.settings.maxNodesPerTile, SettingsValues.nodeChoices[3])

        settings.update { $0.toolchainUpdates = .monthly }
        XCTAssertEqual(screen.dropdown(.toolchainUpdates, ctx)?.labels.count, 6)
        XCTAssertEqual(
            screen.dropdown(.toolchainUpdates, ctx)?.at,
            ToolchainUpdates.allCases.firstIndex(of: .monthly)
        )
        screen.choose(
            .toolchainUpdates,
            at: ToolchainUpdates.allCases.firstIndex(of: .never)!,
            ctx
        )
        XCTAssertEqual(ctx.settings.settings.toolchainUpdates, .never)

        settings.update { $0.javaHeapGB = 0 }
        XCTAssertEqual(screen.dropdown(.heap, ctx)?.at, 0)
        XCTAssertTrue(
            screen.dropdown(.heap, ctx)?.labels.first?.contains("auto") ?? false,
            "a heap of nothing reads as automatic, with the size it worked out"
        )
        screen.choose(.heap, at: 4, ctx)
        XCTAssertEqual(ctx.settings.settings.javaHeapGB, SettingsValues.heapChoices[4])

        screen.choose(.keepWork, at: 1, ctx)
        XCTAssertTrue(ctx.settings.settings.keepWorkFiles)
        screen.choose(.keepWork, at: 0, ctx)
        XCTAssertFalse(ctx.settings.settings.keepWorkFiles)
    }

    func testAStoredValueOutsideTheListIsInTheList() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }
        let screen = SettingsValues(screen: SettingsScreen())

        settings.update {
            $0.maxNodesPerTile = 1_000_000; $0.javaHeapGB = 10
        }
        for (field, label) in [(SettingsField.maxNodes, "1000k"), (.heap, "10 GB")] {
            let list = screen.dropdown(field, ctx)
            XCTAssertEqual(list.map { $0.labels[$0.at] }, label)
        }
        screen.choose(.maxNodes, at: 0, ctx)
        XCTAssertEqual(ctx.settings.settings.maxNodesPerTile, SettingsValues.nodeChoices[0])
        screen.adjust(.heap, by: 1, ctx)
        XCTAssertEqual(ctx.settings.settings.javaHeapGB, 12)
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
        settle(screen)
        _ = screen.handle(.enter, ctx: ctx)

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

    /// Another program may change the file while a screen of the editor is open.
    private func changeOutside(_ change: (String) -> String) throws {
        try FileTools.write(change(try String(contentsOf: library, encoding: .utf8)), to: library)
    }

    func testAPolygonMovesFromTheLevelItHasInTheFile() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        XCTAssertEqual(screen.rows[safe: 1], .polygon(code: 0x4b, level: 1))
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x4b, to: 3) }
        try changeOutside { $0 + "\n; from outside\n" }
        _ = screen.handle(.left, ctx: ctx)
        let text = try String(contentsOf: library, encoding: .utf8)
        XCTAssertEqual(TypSource.parse(text).drawOrder.first { $0.code == 0x4b }?.level, 2)
        XCTAssertTrue(text.contains("; from outside"))
    }

    func testASectionIsDeletedFromTheFileAsItIsNow() async throws {
        let document = StyleDocument.load(style)
        let screen = TypeBrowserScreen(document: document, kind: .polygon)
        settle(screen)
        let row = try XCTUnwrap(document.rows(.polygon).first { $0.code == 0x16 })
        try changeOutside { $0 + "\n; from outside\n" }
        screen.removeSection(row)
        let text = try String(contentsOf: library, encoding: .utf8)
        XCTAssertNil(TypSource.parse(text).section(.polygon, 0x16))
        XCTAssertTrue(text.contains("; from outside"))
        screen.removeSection(row)
        XCTAssertTrue(screen.notice.isError, "it is gone")

        try changeOutside { $0 + "; and more\n" }
        screen.removeSection(row)
        XCTAssertTrue(screen.document.source?.text.contains("; and more") == true, "read again after a refusal")
    }

    func testAStepIsFromTheLevelOfTheRowWhereAPolygonIsListedTwice() async throws {
        try changeOutside { $0.replacingOccurrences(of: "Type=0x51,2\n", with: "Type=0x51,2\nType=0x4b,2\n") }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        select(screen, steps: 3)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 2))
        _ = screen.handle(.right, ctx: ctx)
        let order = TypSource.parse(try String(contentsOf: library, encoding: .utf8)).drawOrder
        XCTAssertEqual(order.filter { $0.code == 0x4b }.map(\.level), [3])
    }

    func testARefusedStepLeavesTheCursorWhereItWas() async throws {
        try changeOutside { $0.replacingOccurrences(of: "Type=0x51,2\n", with: "Type=0x51,2\nType=0x4b,3\n") }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        select(screen, steps: 3)
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 3))
    }

    func testATypedLevelIsCheckedAgainstTheFileAsItIsNow() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x51, to: 3) }
        for key: KeyEvent in [.enter, .char("4"), .enter] { _ = screen.handle(key, ctx: ctx) }
        XCTAssertFalse(screen.notice.isError, screen.notice.text ?? "")
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x51, to: 1) }
        for key: KeyEvent in [.enter, .char("9"), .enter] { _ = screen.handle(key, ctx: ctx) }
        XCTAssertTrue(screen.notice.isError)
        XCTAssertTrue(screen.rows.contains(.polygon(code: 0x51, level: 1)), "read again after a refusal")
    }

    func testAPolygonFarOverTheOthersGoesDown() async throws {
        try TypLibrary.edit(library) { try DrawOrderEdit.setLevel(in: $0, code: 0x4b, to: 9) }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        select(screen, steps: screen.rows.filter { $0.code != nil }.count - 1)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 9))
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertTrue(screen.notice.isError)
        _ = screen.handle(.left, ctx: ctx)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4b, level: 8))
    }

    func testAnEntryWithoutASectionMovesToo() async throws {
        try changeOutside { $0.replacingOccurrences(of: "Type=0x51,2\n", with: "Type=0x51,2\nType=0x4d,2\n") }
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        select(screen, steps: screen.rows.filter { $0.code != nil }.count - 1)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4d, level: 2))
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertEqual(screen.rows[safe: screen.list.selected], .polygon(code: 0x4d, level: 3))
    }

    func testAPolygonThatTheFileHasNoMoreIsNotListedAgain() async throws {
        let screen = DrawOrderScreen(document: StyleDocument.load(style))
        settle(screen)
        try TypLibrary.edit(library) { try TypSectionEdit.removeSection(in: $0, kind: .polygon, code: 0x4b) }
        _ = screen.handle(.right, ctx: ctx)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertFalse(screen.rows.contains { $0.code == 0x4b })
    }

    /// The screens report it, show the old content, and work again once the file is back.
    func testAFileGoneFromUnderAScreenIsSaid() async throws {
        let text = try Data(contentsOf: library)
        let order = DrawOrderScreen(document: StyleDocument.load(style))
        let types = TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon)
        let editor = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        for screen: Screen in [order, types, editor] { settle(screen) }
        let row = try XCTUnwrap(types.rows.first { $0.code == 0x16 })
        select(editor, steps: try XCTUnwrap(editor.fields.firstIndex { $0.id == "label 0" }))
        FileTools.removeIfPresent(library)

        _ = order.handle(.right, ctx: ctx)
        XCTAssertTrue(order.notice.isError)
        XCTAssertFalse(order.rows.isEmpty)
        types.removeSection(row)
        XCTAssertTrue(types.notice.isError)
        _ = editor.handle(.enter, ctx: ctx)
        _ = editor.handle(.enter, ctx: ctx)
        XCTAssertTrue(editor.messageIsError)
        XCTAssertNotNil(editor.section)
        XCTAssertFalse(FileTools.exists(library), "it is not made again")

        try FileTools.write(text, to: library)
        _ = order.handle(.right, ctx: ctx)
        XCTAssertFalse(order.notice.isError, order.notice.text ?? "")
        types.removeSection(row)
        XCTAssertFalse(types.notice.isError, types.notice.text ?? "")
    }

    func testEnterChangesTheFieldUnderTheCursorWhateverRowsTheFileHasNow() async throws {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        settle(screen)
        let at = try XCTUnwrap(screen.fields.firstIndex { $0.id == "label 25" })
        XCTAssertTrue(screen.fields[..<at].contains { $0.id == "addNight" })
        select(screen, steps: at)
        try TypLibrary.edit(library) { try TypNightEdit.addNightPicture(in: $0, code: 0x2a00) }
        let before = try Data(contentsOf: library)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(screen.editing?.id, "label 25")
        XCTAssertEqual(try Data(contentsOf: library), before)
    }

    func testEnterOnARowThatTheFileHasNoMoreChangesNothing() async throws {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        settle(screen)
        select(screen, steps: try XCTUnwrap(screen.fields.firstIndex { $0.id == "addNight" }))
        try TypLibrary.edit(library) { try TypNightEdit.addNightPicture(in: $0, code: 0x2a00) }
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNil(screen.editing)
        XCTAssertNil(screen.message)
    }

    func testAnEditRefusedForWhatTheFileHasNowShowsTheFile() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        settle(screen)
        select(screen, steps: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
        _ = screen.handle(.enter, ctx: ctx)
        try TypLibrary.edit(library) { try TypSectionEdit.removeSection(in: $0, kind: .polygon, code: 0x16) }
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(screen.messageIsError)
        XCTAssertNil(screen.section)
    }

    /// Its place in the palette may be that of another colour by then.
    func testAColourChangedOutsideIsNotWrittenOver() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        settle(screen)
        select(screen, steps: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
        _ = screen.handle(.enter, ctx: ctx)
        try TypLibrary.edit(library) {
            try TypColourEdit.setColour(in: $0, kind: .polygon, code: 0x16, colourIndex: 0, to: "#123456", tag: "Xpm")
        }
        let before = try Data(contentsOf: library)
        screen.draft = "#654321"
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(screen.messageIsError)
        XCTAssertNil(screen.editing)
        XCTAssertEqual(try Data(contentsOf: library), before)
        // Of the file as shown now.
        _ = screen.handle(.enter, ctx: ctx)
        screen.draft = "#654321"
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertFalse(screen.messageIsError, screen.message ?? "")
        XCTAssertNotEqual(try Data(contentsOf: library), before)
    }

    /// 0 is the colour of the day, 1 of the night.
    func testAWrongColourStaysToBeCorrectedWhileItsPlaceIsThere() async throws {
        let library = try XCTUnwrap(library)
        for (night, changed, isOpen) in [
            (false, nil, true), (false, 1, true), (false, 0, false), (true, 0, true), (true, 1, false)
        ] as [(Bool, Int?, Bool)] {
            let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
            settle(screen)
            select(screen, steps: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
            if night { _ = screen.handle(.right, ctx: ctx) }
            _ = screen.handle(.enter, ctx: ctx)
            if let changed {
                try TypLibrary.edit(library) {
                    try TypColourEdit.setColour(
                        in: $0,
                        kind: .polygon,
                        code: 0x16,
                        colourIndex: changed,
                        to: night ? "#12345\(changed)" : "#65432\(changed)",
                        tag: "Xpm"
                    )
                }
            }
            screen.draft = "no colour"
            _ = screen.handle(.enter, ctx: ctx)
            XCTAssertTrue(screen.messageIsError)
            XCTAssertEqual(screen.editing != nil, isOpen, "\(night) \(changed ?? -1)")
            XCTAssertEqual(screen.draft, isOpen ? "no colour" : "")
        }
    }

    /// The rows are those of the day. A night colour may have none.
    func testANightColourWithoutARowIsNoLongerEdited() async throws {
        func write(day: [String]) throws {
            func block(_ tag: String, _ colours: [String]) -> String {
                let keys = ["a", "b"].prefix(colours.count)
                let palette = zip(keys, colours).map { "\"\($0) c \($1)\"\n" }.joined()
                return "\(tag)=\"2 1 \(colours.count) 1\"\n\(palette)\"a\(keys.last ?? "a")\"\n"
            }
            let point = block("DayXpm", day) + block("NightXpm", ["#111111", "#222222"])
            let text = "[_id]\nFID=6324\n[end]\n[_point]\nType=0x2a00\n\(point)String=0x19,Кафе\n[end]\n"
            try FileTools.write(text, to: library)
        }
        try write(day: ["#AAAAAA", "#BBBBBB"])
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        settle(screen)
        select(screen, steps: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 1" }))
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNotNil(screen.editing)
        try write(day: ["#AAAAAA"])
        screen.draft = "no colour"
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(screen.messageIsError)
        XCTAssertNil(screen.editing)
    }

    /// The change comes while this one waits for the library.
    func testAColourChangedDuringTheWaitIsNotWrittenOver() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        settle(screen)
        select(screen, steps: try XCTUnwrap(screen.fields.firstIndex { $0.id == "colour 0" }))
        _ = screen.handle(.enter, ctx: ctx)
        let isHeld = Locked(false), file = try XCTUnwrap(library)
        Thread.detachNewThread {
            TypLibrary.alone(in: file.deletingLastPathComponent()) {
                isHeld.withLock { $0 = true }
                Thread.sleep(forTimeInterval: 0.5)
                try? TypLibrary.edit(file, library: file.deletingLastPathComponent()) {
                    try TypColourEdit.setColour(
                        in: $0,
                        kind: .polygon,
                        code: 0x16,
                        colourIndex: 0,
                        to: "#123456",
                        tag: "Xpm"
                    )
                }
            }
        }
        try await eventually("the lock", within: 10) { isHeld.withLock { $0 } }
        screen.draft = "#654321"
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(screen.messageIsError)
        XCTAssertNil(screen.editing)
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("#123456"))
    }

    func testADrawingOfAFileThatIsGoneIsNotCalledMissing() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        settle(screen)
        select(screen, steps: try XCTUnwrap(screen.fields.firstIndex { $0.id == "drawPicture" }))
        FileTools.removeIfPresent(library)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(screen.messageIsError)
        XCTAssertTrue(screen.message?.contains(library.lastPathComponent) == true, screen.message ?? "")
    }

    func testAFieldIsWrittenToTheFileAsItIsNow() async throws {
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x16, onEdited: {})
        settle(screen)
        let at = try XCTUnwrap(screen.fields.firstIndex { if case .label = $0 { return true } else { return false } })
        select(screen, steps: at)
        try changeOutside { $0 + "\n; from outside\n" }
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNotNil(screen.document.source?.text.range(of: "; from outside"), "read again")
        try changeOutside { $0 + "; and more\n" }
        screen.draft = "Lorem"
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertFalse(screen.messageIsError)
        let text = try String(contentsOf: library, encoding: .utf8)
        XCTAssertEqual(TypSource.parse(text).section(.polygon, 0x16)?.englishLabel, "Lorem")
        XCTAssertTrue(text.contains("; and more"))
    }

    func testAChoiceIsTheValueOnTheScreenWhateverTheFileHasByNow() async {
        let stored = ctx.settings.settings
        let settings = ctx.settings
        addTeardownBlock { @MainActor in settings.update { $0 = stored } }
        settings.update { $0.javaHeapGB = 10 }
        let values = SettingsValues(screen: SettingsScreen())
        let at = values.dropdown(.heap, ctx)?.labels.firstIndex(of: "16 GB")
        SettingsStore().update { $0.javaHeapGB = 8 }
        values.choose(.heap, at: at ?? 0, ctx)
        XCTAssertEqual(settings.settings.javaHeapGB, 16)

        settings.update { $0.maxNodesPerTile = 1_234_567 }
        let labels = values.dropdown(.maxNodes, ctx)?.labels ?? []
        SettingsStore().update { $0.maxNodesPerTile = SettingsValues.nodeChoices[0] }
        values.choose(.maxNodes, at: labels.count - 1, ctx)
        XCTAssertEqual(settings.settings.maxNodesPerTile, SettingsValues.nodeChoices.last)
    }

    func testAChangeThatTheSettingsFileRefusedIsNotSaidToBeMade() async throws {
        let file = Paths.settingsFile
        let kept = try? Data(contentsOf: file)
        let was = L10n.current
        let other = ProfileStore(ctx.settings).add(named: "zz")
        ProfileStore(ctx.settings).use(other.id)
        FileTools.removeIfPresent(file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        defer {
            L10n.use(was)
            FileTools.removeIfPresent(file)
            if let kept { try? FileTools.write(kept, to: file) }
        }
        let settings = SettingsScreen()
        SettingsValues(screen: settings).choose(.uiLanguage, at: Lang.allCases.firstIndex(of: was) ?? 0, ctx)
        XCTAssertNotEqual(settings.message, t("saved"))
        XCTAssertNotNil(settings.message)

        let detail = StyleDetailScreen(style: style)
        settle(detail)
        _ = detail.handle(.char("d"), ctx: ctx)
        XCTAssertTrue(detail.messageIsError)

        let list = StyleListScreen()
        selectLibraryStyle(list)
        _ = list.handle(.char("m"), ctx: ctx)
        XCTAssertTrue(list.notice.isError)

        let profiles = ProfilesScreen()
        settle(profiles)
        for _ in 0..<2 {
            _ = profiles.handle(.char("m"), ctx: ctx)
            XCTAssertTrue(profiles.notice.isError)
        }

        ctx.settings.update { $0.defaultStyleID = style.id }
        _ = list.handle(.char("r"), ctx: ctx)
        for key: KeyEvent in [.char("2"), .enter] { _ = list.handle(key, ctx: ctx) }
        XCTAssertFalse(FileTools.exists(library))
        XCTAssertTrue(list.notice.isError)
        let now = list.styles.first { $0.id == ctx.settings.settings.defaultStyleID }
        XCTAssertNotNil(now)
        list.notice.clear()
        for key: KeyEvent in [.char("d"), .char("y")] { _ = list.handle(key, ctx: ctx) }
        XCTAssertNil(list.confirming)
        XCTAssertTrue(list.notice.isError)
    }

    func testEnterOnTheDrawingRowOpensSomethingToChooseADrawingWith() async {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        settle(screen)
        XCTAssertTrue(pushed(screen.handle(.enter, ctx: ctx)) is IconDonorScreen)
    }

    func testEnterOnTheDrawRowOpensThePixelEditor() async {
        let screen = TypeEditScreen(style: style, kind: .point, code: 0x2a00, onEdited: {})
        settle(screen)
        _ = screen.handle(.down, ctx: ctx)
        XCTAssertTrue(pushed(screen.handle(.enter, ctx: ctx)) is PixelEditorScreen)
    }

    func testTheEditorOffersDayAndNightOnAColourRow() async {
        let screen = TypeEditScreen(style: style, kind: .line, code: 0x07, onEdited: {})
        settle(screen)
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.down, ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.contains { $0.label == "day / night" },
            "\(screen.footerHints.map(\.label))"
        )
    }

    func testSpacePaintsAndUndoPutsItBack() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        settle(screen)
        XCTAssertFalse(screen.title.hasSuffix("·"), "nothing changed yet")

        _ = screen.handle(.char("]"), ctx: ctx)  // a different colour
        _ = screen.handle(.char(" "), ctx: ctx)  // paint with it
        XCTAssertTrue(screen.title.hasSuffix("·"), "space should paint")

        _ = screen.handle(.char("u"), ctx: ctx)
        XCTAssertFalse(screen.title.hasSuffix("·"), "u should undo it")
    }

    func testThePixelEditorOffersAPickerWhereAColourIsWanted() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        settle(screen)
        _ = screen.handle(.char("a"), ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.contains { $0.key == "^P" },
            "adding a colour should offer the picker"
        )

        _ = screen.handle(.ctrl("p"), ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.contains { $0.label == "take it" },
            "^P should open it"
        )

        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertFalse(
            screen.footerHints.contains { $0.label == "take it" },
            "esc should go back to typing, not out of the prompt"
        )
    }

    func testThePickerIsNotOfferedWhereAColourIsNotWanted() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        settle(screen)
        _ = screen.handle(.char("s"), ctx: ctx)
        XCTAssertFalse(screen.footerHints.contains { $0.key == "^P" })
    }

    func testMovingThePointerMovesTheCursorWithoutPainting() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        settle(screen)
        let event = MouseEvent(
            action: .move,
            x: 2 + 3 + 5 * 2,
            y: 2 + 1 + 1 + 4,
            isPrimary: false
        )
        _ = screen.handle(.mouse(event), ctx: ctx)
        XCTAssertFalse(screen.title.hasSuffix("·"), "hovering must not change the picture")
    }

    func testTabMovesBetweenThePictureAndTheColourList() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        settle(screen)
        XCTAssertTrue(screen.footerHints.contains { $0.label == "choose a colour" })

        _ = screen.handle(.tab, ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.contains { $0.label == "the colour you paint with" },
            "tab should hand the arrows to the colour list"
        )

        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.tab, ctx: ctx)
        XCTAssertTrue(
            screen.footerHints.contains { $0.label == "choose a colour" },
            "tab should hand them back"
        )
    }

    func testTheColourInHandIsWhatSpacePaintsWith() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        settle(screen)
        // Painting with the same colour changes nothing.
        _ = screen.handle(.tab, ctx: ctx)
        _ = screen.handle(.down, ctx: ctx)
        _ = screen.handle(.tab, ctx: ctx)
        _ = screen.handle(.char(" "), ctx: ctx)
        XCTAssertTrue(screen.title.hasSuffix("·"), "the colour in hand should be painted")
    }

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
        settle(opening)
        XCTAssertTrue(
            pushed(opening.handle(.enter, ctx: ctx)) is ProfileEditScreen,
            "⏎ is advertised as \"open\" and must open something"
        )

        let making = ProfilesScreen()
        settle(making)
        _ = making.handle(.char("n"), ctx: ctx)
        XCTAssertTrue(making.footerHints.contains { $0.label == "cancel" }, "n should ask")
        for c in "Gamma" { _ = making.handle(.char(c), ctx: ctx) }
        XCTAssertTrue(pushed(making.handle(.enter, ctx: ctx)) is ProfileEditScreen, "n")
        XCTAssertNotNil(ProfileStore(settings).all.first { $0.name == "Gamma" })

        for key: Character in ["c", "r"] {
            let screen = ProfilesScreen()
            settle(screen)
            _ = screen.handle(.char(key), ctx: ctx)
            XCTAssertTrue(
                screen.footerHints.contains { $0.label == "cancel" },
                "\(key) should ask for a name"
            )
        }

        let deleting = ProfilesScreen()
        settle(deleting)
        _ = deleting.handle(.char("d"), ctx: ctx)
        XCTAssertTrue(
            deleting.footerHints.contains { $0.label == "keep it" },
            "d should ask before deleting"
        )

        let searching = ProfilesScreen()
        settle(searching)
        _ = searching.handle(.char("/"), ctx: ctx)
        XCTAssertTrue(searching.footerHints.contains { $0.label == "clear" }, "/")

        let choosing = ProfilesScreen()
        settle(choosing)
        _ = choosing.handle(.down, ctx: ctx)
        _ = choosing.handle(.char("m"), ctx: ctx)
        XCTAssertNotEqual(ProfileStore(settings).current.id, "a")
    }

    func testTheProfileListReachesItsCommandsFromARussianLayout() async {
        let screen = ProfilesScreen()
        settle(screen)
        _ = screen.handle(.char("в"), ctx: ctx)
        // A question, or a refusal with 1 profile.
        XCTAssertTrue(
            screen.footerHints.contains { $0.label == "keep it" }
                || ProfileStore(ctx.settings).all.count == 1
        )
    }

    func testTheDrawingScreenAsksForThePointer() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        XCTAssertTrue(screen.wantsMouse)
        // Mouse reporting takes text selection from the terminal.
        XCTAssertFalse(StyleListScreen().wantsMouse)
        XCTAssertFalse(TypeBrowserScreen(document: StyleDocument.load(style)).wantsMouse)
    }

    func testAClickLandsOnThePixelUnderIt() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(
                style: style,
                kind: .point,
                code: 0x2a00,
                onSaved: {}
            )
        )
        settle(screen)
        _ = screen.handle(.char("]"), ctx: ctx)
        // The canvas starts 3 columns in and 1 row down.
        let event = MouseEvent(
            action: .press,
            x: 2 + 3 + 4 * 2,
            y: 2 + 1 + 1 + 3,
            isPrimary: true
        )
        _ = screen.handle(.mouse(event), ctx: ctx)
        XCTAssertTrue(screen.title.hasSuffix("·"), "a click on the canvas should paint")
    }

    private func select(_ screen: Screen, steps: Int) {
        for _ in 0..<steps { _ = screen.handle(.down, ctx: ctx) }
    }

    /// Several screens build their rows when drawn.
    private func settle(_ screen: Screen, width: Int = 110, height: Int = 40) {
        let surface = Surface()
        surface.resize(width, height)
        surface.clear(ctx.theme.base)
        screen.tick(ctx)
        screen.render(
            into: surface,
            rect: Rect(x: 2, y: 2, w: width - 4, h: height - 4),
            ctx: ctx
        )
    }

    private func pushed(_ route: Route) -> Screen? {
        if case .push(let screen) = route { return screen }
        return nil
    }

    private func selectLibraryStyle(_ screen: StyleListScreen, named name: String? = nil) {
        settle(screen)
        _ = screen.handle(.char("/"), ctx: ctx)
        for c in name ?? style.name { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        settle(screen)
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
        select(screen, steps: index)
    }

    private func installFakeSeaPack() throws {
        Folders.ensure(Paths.tools)
        try FileTools.write(ZipFixture.whole(bytes: 2_000_000), to: Paths.seaData)
        addTeardownBlock { FileTools.removeIfPresent(Paths.seaData) }
    }

    /// A probe runs every tool for its version, which takes seconds.
    private func knownToolchain() -> ToolchainScreen {
        func tool(_ id: ToolID, _ name: String) -> ToolStatus {
            ToolStatus(id: id, name: name, detail: "", isReady: true, installable: true)
        }
        ctx.useForTesting(tools: [
            tool(.java, "Java"),
            tool(.mkgmap, "mkgmap"),
            tool(.sea, "coastlines"),
            tool(.bounds, "boundaries")
        ])
        let screen = ToolchainScreen()
        screen.tick(ctx)
        return screen
    }
}

private extension StyleListScreen {
    func alsoSettled(_ test: ScreenKeysTests) -> StyleListScreen {
        test.settleForTests(self)
        return self
    }
}

extension ScreenKeysTests {
    func settleForTests(_ screen: Screen) { settle(screen) }

    func testTheNightFollowsTheDaysPixels() async {
        let day = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 3,
            charsPerPixel: 1,
            palette: [(key: "a", colour: "#FF0000"), (key: "b", colour: "#00FF00"), (key: "c", colour: "#0000FF")],
            rows: ["ac"]
        )
        let night = XpmBlock(
            width: 1,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "a", colour: "#110000"), (key: "b", colour: "#001100")],
            rows: ["a"]
        )
        let joined = PixelEditorScreen.night(night, onTheDrawingOf: day)
        XCTAssertEqual(joined.width, 2)
        XCTAssertEqual(joined.rows, ["ac"])
        XCTAssertEqual(joined.palette.map(\.colour), ["#110000", "#001100", "#0000FF"])
    }

    func testANightIsPairedWithTheDayByItsPixels() async {
        let day = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "a", colour: nil), (key: "b", colour: "#FF0000")],
            rows: ["ab"]
        )
        let reordered = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "x", colour: "#110000"), (key: "y", colour: "#222222")],
            rows: ["yx"]
        )
        let paired = PixelEditorScreen.aligned(reordered, to: day)
        XCTAssertEqual(paired?.rows, ["ab"])
        XCTAssertEqual(paired?.palette.map(\.colour), ["#222222", "#110000"])

        let apart = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "x", colour: "#110000"), (key: "y", colour: "#222222")],
            rows: ["xx"]
        )
        XCTAssertNotNil(PixelEditorScreen.aligned(apart, to: day), "2 day colours under 1 night one pair")
        let split = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "a", colour: nil), (key: "b", colour: "#FF0000")],
            rows: ["aa"]
        )
        let night = XpmBlock(
            width: 2,
            height: 1,
            declaredColours: 2,
            charsPerPixel: 1,
            palette: [(key: "x", colour: "#110000"), (key: "y", colour: "#222222")],
            rows: ["xy"]
        )
        XCTAssertNil(PixelEditorScreen.aligned(night, to: split), "1 day colour under 2 night ones")
    }

    func testAStrokeStartedOffTheCanvasHasItsOwnUndo() async throws {
        let screen = try XCTUnwrap(
            PixelEditorScreen(style: style, kind: .point, code: 0x2a00, onSaved: {})
        )
        settle(screen)
        _ = screen.handle(.char("]"), ctx: ctx)
        let before = try XCTUnwrap(screen.grid())
        _ = screen.handle(.mouse(MouseEvent(action: .press, x: 0, y: 0, isPrimary: true)), ctx: ctx)
        // 1 pixel would be undone even pixel by pixel.
        for column in [4, 5] {
            _ = screen.handle(
                .mouse(MouseEvent(action: .drag, x: 2 + 3 + column * 2, y: 2 + 1 + 1 + 3, isPrimary: true)),
                ctx: ctx
            )
        }
        XCTAssertTrue(screen.title.hasSuffix("·"), "the drag should paint")
        _ = screen.handle(.char("u"), ctx: ctx)
        XCTAssertFalse(screen.title.hasSuffix("·"), "u should take the whole stroke back")
        XCTAssertEqual(try XCTUnwrap(screen.grid()), before)
    }
}

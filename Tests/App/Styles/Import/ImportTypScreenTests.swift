import XCTest

@testable import kmap

/// The rights question before an import: Enter on a candidate copies nothing, and the copy is made
/// only after the confirmation.
/// `@MainActor` because of the screens, and every test is `async` because the generated test list
/// on Linux cannot name a synchronous main-actor method.
@MainActor
final class ImportTypScreenTests: XCTestCase {
    private var ctx: AppContext!
    /// Real files, as a missing one is refused before any question.
    private var lone = "", other = "", small = ""

    override func setUp() {
        // On Linux `setUp` is nonisolated.
        MainActor.assumeIsolated {
            super.setUp()
            ctx = AppContext()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
                "consent-\(UUID().uuidString.prefix(8))"
            )
            Folders.ensure(folder)
            addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
            for name in ["lone.txt", "another.txt", "a.txt"] {
                try? FileTools.write(TypFixture.source, to: folder.appendingPathComponent(name))
            }
            lone = folder.appendingPathComponent("lone.txt").path
            other = folder.appendingPathComponent("another.txt").path
            small = folder.appendingPathComponent("a.txt").path
        }
    }

    private func frame(_ screen: Screen, width: Int = 110, height: Int = 34) -> String {
        let s = Surface()
        s.resize(width, height)
        s.clear(ctx.theme.base)
        screen.tick(ctx)
        screen.render(into: s, rect: Rect(x: 2, y: 1, w: width - 4, h: height - 2), ctx: ctx)
        return s.compose()
    }

    /// The screen in path mode with `path` typed in, independent of the drives of this machine. A
    /// lone TYP has a question of its own first, which `pastTheFirstQuestion` confirms, leaving the
    /// rights question.
    private func screenAsking(
        _ path: String,
        pastTheFirstQuestion: Bool = true
    ) -> ImportTypScreen {
        let screen = ImportTypScreen()
        _ = frame(screen)
        _ = screen.handle(.tab, ctx: ctx)
        for c in path { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        if pastTheFirstQuestion, !ImgContainer.isImg(URL(fileURLWithPath: path)) {
            _ = screen.handle(.right, ctx: ctx)
            _ = screen.handle(.enter, ctx: ctx)
        }
        return screen
    }

    // MARK: The question a lone TYP gets first

    func testALoneTypIsToldWhatTakingItAloneCosts() async {
        let screen = screenAsking(lone, pastTheFirstQuestion: false)
        let drawn = frame(screen)
        XCTAssertTrue(
            drawn.contains(t("Only the drawing").uppercased()),
            "the first question is about the file, not about copyright"
        )
        XCTAssertFalse(drawn.contains("IMPORTANT"), "the rights question comes after it")
    }

    func testDecliningThatQuestionImportsNothing() async {
        let screen = screenAsking(lone, pastTheFirstQuestion: false)
        _ = screen.handle(.esc, ctx: ctx)
        let drawn = frame(screen)
        XCTAssertTrue(drawn.contains(t("nothing was imported")))
        XCTAssertFalse(drawn.contains("IMPORTANT"), "and the rights question never came up")
    }

    func testAgreeingToItLeadsToTheRightsQuestion() async {
        let screen = screenAsking(lone)
        XCTAssertTrue(frame(screen).contains("IMPORTANT"))
    }

    func testEnterAsksBeforeItTakesAnything() async {
        let screen = screenAsking(lone)
        let drawn = frame(screen)
        XCTAssertTrue(drawn.contains("IMPORTANT"), "⏎ has to put the question up")
        XCTAssertTrue(
            drawn.contains("lone.txt"),
            "and name the file it is about"
        )
        // The error of an import that went ahead.
        XCTAssertFalse(drawn.contains("no such file"))
    }

    func testTheFooterBelongsToTheDialogWhileItIsUp() async {
        let screen = screenAsking(lone)
        XCTAssertTrue(screen.footerHints.contains { $0.key == "←→" })
        XCTAssertFalse(screen.footerHints.contains { $0.label == t("type a path") })
    }

    func testCancellingImportsNothing() async {
        let screen = screenAsking(lone)
        _ = screen.handle(.esc, ctx: ctx)
        let drawn = frame(screen)
        XCTAssertFalse(drawn.contains("IMPORTANT"), "the question is gone")
        XCTAssertTrue(drawn.contains(t("nothing was imported")))
        XCTAssertFalse(drawn.contains("no such file"), "and nothing was attempted")
    }

    func testEnterOnItsOwnCancelsRatherThanImporting() async {
        // The cursor starts on cancel.
        let screen = screenAsking(lone)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(frame(screen).contains(t("nothing was imported")))
    }

    func testConfirmingRunsTheImport() async {
        // The library of the test run, emptied after.
        let before = Set(TypLibrary.contents())
        defer { for url in Set(TypLibrary.contents()).subtracting(before) { try? TypEntry.delete(url) } }
        let screen = screenAsking(lone)
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        let drawn = frame(screen)
        XCTAssertFalse(drawn.contains("IMPORTANT"))
        XCTAssertFalse(drawn.contains(t("nothing was imported")))
        XCTAssertFalse(Set(TypLibrary.contents()).subtracting(before).isEmpty, "the import ran")
    }

    func testAMissingFileIsSaidBeforeAnyQuestion() async {
        let screen = screenAsking("/tmp/does-not-exist-\(UUID().uuidString).typ", pastTheFirstQuestion: false)
        let drawn = frame(screen)
        XCTAssertFalse(drawn.contains(t("Only the drawing").uppercased()))
        XCTAssertFalse(drawn.contains("IMPORTANT"))
        XCTAssertTrue(drawn.contains("no such file"))
    }

    /// A link to a file counts as the file.
    func testAFileBehindALinkIsAskedAbout() async throws {
        let link = URL(fileURLWithPath: lone).deletingLastPathComponent().appendingPathComponent("linked.txt")
        // On Windows a link needs a privilege that a test run may lack.
        guard (try? FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: lone)) != nil else {
            throw XCTSkip("no symbolic links here")
        }
        let screen = screenAsking(link.path, pastTheFirstQuestion: false)
        XCTAssertTrue(frame(screen).contains(t("Only the drawing").uppercased()))
    }

    func testTheQuestionIsAskedInTheLanguageOnScreen() async {
        let was = L10n.current
        defer { L10n.use(was) }

        L10n.use(.ru)
        let russian = screenAsking(small)
        XCTAssertTrue(frame(russian).contains("ВАЖНО"))
        _ = russian.handle(.right, ctx: ctx)
        XCTAssertTrue(
            russian.footerHints.contains { $0.label == "подтверждаю" },
            "the confirming answer has to be readable to whoever is agreeing"
        )

        L10n.use(.en)
        let english = screenAsking(small)
        XCTAssertTrue(frame(english).contains("IMPORTANT"))
        _ = english.handle(.right, ctx: ctx)
        XCTAssertTrue(english.footerHints.contains { $0.label == "I confirm" })
    }

    func testItIsAskedAgainForTheNextFile() async {
        // An answer is for 1 file.
        let screen = screenAsking(lone)
        _ = screen.handle(.esc, ctx: ctx)
        for _ in 0..<300 { _ = screen.handle(.backspace, ctx: ctx) }
        for c in other { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        // Both questions again, in order.
        XCTAssertTrue(frame(screen).contains(t("Only the drawing").uppercased()))
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertTrue(frame(screen).contains("IMPORTANT"))
    }

    // MARK: A file already held

    /// A file already in the library is refused without a rights question, with the name of its
    /// entry.
    func testAFileAlreadyHeldIsRefusedRatherThanCopiedAgain() async throws {
        // Both folders, as the import list also compares with the originals.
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

        // A binary imported as usual, so it has an original beside it.
        var bytes = [UInt8](repeating: 0, count: 0x60)
        bytes[0] = 0x5B
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        bytes[0x2F] = 0x2B
        bytes[0x31] = 0x01
        let source = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("zz-consent-\(UUID().uuidString.prefix(6)).typ")
        try FileTools.write(Data(bytes), to: source)
        addTeardownBlock { try? FileManager.default.removeItem(at: source) }
        let taken = try TypImport.take(at: source)

        let held = Set(TypLibrary.contents())
        let screen = screenAsking(source.path)
        let drawn = frame(screen)

        XCTAssertFalse(
            drawn.contains("IMPORTANT"),
            "nothing to ask about — it is already here"
        )
        XCTAssertTrue(
            drawn.contains(taken.url.deletingPathExtension().lastPathComponent),
            "the refusal names the entry it is already in"
        )
        XCTAssertEqual(Set(TypLibrary.contents()), held, "and nothing was copied")
    }

    func testThePathOffersBrowsing() async {
        let screen = ImportTypScreen()
        _ = frame(screen)
        _ = screen.handle(.tab, ctx: ctx)
        XCTAssertEqual(screen.footerHints.contains { $0.key == "^O" }, FilePicker.isAvailable)
    }

    /// Its copy is in the library, so another Enter makes no 2nd one.
    func testATypThatCannotBeDecodedIsTakenOnce() async throws {
        var bytes = [UInt8](repeating: 0xFF, count: 0x100)
        bytes[0] = 0x5B
        for (i, b) in Array("GARMIN TYP".utf8).enumerated() { bytes[2 + i] = b }
        let name = "zz-broken-\(UUID().uuidString.prefix(6).lowercased())"
        let file = URL(fileURLWithPath: lone).deletingLastPathComponent().appendingPathComponent(name + ".typ")
        try FileTools.write(Data(bytes), to: file)
        func copies() -> [URL] { TypLibrary.contents().filter { $0.lastPathComponent.hasPrefix(name) } }
        addTeardownBlock { for copy in copies() { FileTools.removeIfPresent(copy) } }
        let screen = screenAsking(file.path)
        _ = screen.handle(.right, ctx: ctx)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertEqual(copies().count, 1)
        XCTAssertTrue(screen.notice.isError)
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNil(screen.warning)
        XCTAssertEqual(copies().count, 1)
    }
}

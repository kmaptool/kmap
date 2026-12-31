import XCTest

@testable import kmap

@MainActor
final class StyleDetailScreenTests: LibraryStyleTestCase {
    func testARefusalOfTheSettingsFileIsSaid() async throws {
        try refuseSettings()
        let screen = StyleDetailScreen(style: style)
        drawn(screen)
        press(.char("d"), on: screen)
        XCTAssertTrue(screen.notice.isError)
    }

    func testABuiltinIsCopiedToEdit() async throws {
        let builtin = try XCTUnwrap(ctx.styles.availableStyles().first { $0.origin == .builtin && $0.hasTYP })
        let screen = StyleDetailScreen(style: builtin), before = Set(TypLibrary.contents())
        drawn(screen)
        guard case .replace(let next) = press(.ctrl("f"), on: screen) else { return XCTFail("no copy is opened") }
        let copy = try XCTUnwrap(Set(TypLibrary.contents()).subtracting(before).first)
        XCTAssertEqual((next as? StyleDetailScreen)?.document.sourceURL?.lastPathComponent, copy.lastPathComponent)
        XCTAssertEqual((next as? StyleDetailScreen)?.document.isEditable, true)
        XCTAssertEqual(try Data(contentsOf: copy), try Data(contentsOf: try XCTUnwrap(builtin.typURL)))
    }

    func testTheFileIsReadAgainAfterAnotherScreen() async throws {
        let screen = StyleDetailScreen(style: style)
        drawn(screen)
        press(.enter, on: screen)
        try changeOutside { $0.replacingOccurrences(of: "ProductCode=1", with: "ProductCode=7") }
        drawn(screen)
        XCTAssertEqual(screen.document.productID, 7)
    }

    /// Deleted by hand after the list was read.
    func testAStyleThatIsGoneSaysSo() async throws {
        let screen = StyleDetailScreen(style: style), was = ctx.settings.settings.defaultStyleID
        FileTools.removeIfPresent(library)
        press(.enter, on: screen)
        let gone = StyleDetailScreen(style: style)
        XCTAssertTrue(drawn(gone).contains(library.lastPathComponent))
        XCTAssertFalse(drawn(gone).contains(t("This style ships no TYP. The device").prefix(20)))
        press(.char("d"), on: gone)
        XCTAssertTrue(gone.notice.isError)
        XCTAssertEqual(ctx.settings.settings.defaultStyleID, was)
    }

    /// The texts above the list are cut, not the list.
    func testTheSelectedRowIsDrawnOnAnyTerminal() async throws {
        let was = L10n.current
        defer { L10n.use(was) }
        let builtin = try XCTUnwrap(ctx.styles.availableStyles().first { $0.origin == .builtin && $0.hasTYP })
        for language in Lang.allCases {
            L10n.use(language)
            for style in [builtin, try XCTUnwrap(style)] {
                for height in 10...40 {
                    let screen = StyleDetailScreen(style: style)
                    for row in screen.rows {
                        let shown = drawn(screen, width: 80, height: height)
                        XCTAssertTrue(shown.contains("› \(row.label)"), "\(row.label) at \(height)")
                        XCTAssertTrue(shown.contains(style.name))
                        press(.down, on: screen)
                    }
                }
            }
        }
    }

    /// The note on a read-only style is cut first.
    func testTheCoverageIsWholeOnAnOrdinaryTerminal() async throws {
        let was = L10n.current, defaultID = ctx.settings.settings.defaultStyleID
        defer {
            L10n.use(was)
            ctx.settings.update { $0.defaultStyleID = defaultID }
        }
        try useRules()
        for language in Lang.allCases {
            L10n.use(language)
            for style in ctx.styles.availableStyles() where style.origin == .builtin && style.hasTYP {
                let screen = StyleDetailScreen(style: style)
                for (height, hasMessage) in [(24, false), (24, true), (22, true)] {
                    drawn(screen)
                    if hasMessage { press(.char("d"), on: screen) }
                    let shown = drawn(screen, width: 80, height: height)
                    for kind in MapElementKind.allCases {
                        let row = kind.plural.padded(to: 12)
                        XCTAssertTrue(shown.contains(row), "\(style.name): \(kind) \(language) \(height)\n\(shown)")
                    }
                }
            }
        }
    }

    /// 1 rule file is enough for the coverage.
    private func useRules() throws {
        let lines = StyleFolders.base.appendingPathComponent("lines")
        guard !FileTools.exists(lines) else { return }
        let isNew = !FileTools.exists(StyleFolders.base)
        Folders.ensure(StyleFolders.base)
        try FileTools.write("highway=path [0x16 resolution 24]\n", to: lines)
        addTeardownBlock { FileTools.removeIfPresent(isNew ? StyleFolders.base : lines) }
    }

    /// Where neither the note nor the coverage has room.
    func testThereIsOneBlankRowOverTheList() async throws {
        let builtin = try XCTUnwrap(ctx.styles.availableStyles().first { $0.origin == .builtin && $0.hasTYP })
        for height in 14...30 {
            let shown = drawn(StyleDetailScreen(style: builtin), width: 80, height: height)
            let rows = shown.split(separator: "\n", omittingEmptySubsequences: false)
            let rule = try XCTUnwrap(rows.firstIndex { $0.contains(t("edit").uppercased() + " ") }, "\(height)")
            let blanks = rows[..<rule].reversed().prefix { $0.allSatisfy(\.isWhitespace) }.count
            XCTAssertEqual(blanks, 1, "\(height)\n\(shown)")
        }
    }
}

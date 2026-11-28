import XCTest

@testable import kmap

/// Nothing on a lifted ground is in faint or in the rule's colour: every screen is drawn
/// with the cursor on each row, in both languages and at 2 sizes.
@MainActor
final class SelectionContrastTests: XCTestCase {
    /// More than the longest form has.
    private static let rows = 30

    private var ctx: AppContext!
    private var style: MapStyle!

    override func setUpWithError() throws {
        try MainActor.assumeIsolated {
            ctx = AppContext()
            let before = Set(TypLibrary.contents().map(\.lastPathComponent))
            addTeardownBlock {
                for url in TypLibrary.contents() where !before.contains(url.lastPathComponent) {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            let library = try TypLibrary.adopt(
                source: TypFixture.source,
                named: "zz-contrast-\(UUID().uuidString.prefix(8))"
            )
            style = try XCTUnwrap(StyleCatalog.libraryStyle(at: library))
        }
    }

    private var screens: [(String, () -> Screen)] {
        let style = self.style!
        let ctx = self.ctx!
        let region = Region(
            id: "large-region",
            name: "Large Inland Region",
            parentID: nil,
            pbfURL: nil,
            bbox: BBox(minLon: 32.15, minLat: 43.18, maxLon: 36.68, maxLat: 46.25),
            boxes: [],
            childIDs: []
        )
        return [
            ("main menu", { MainMenuScreen() }),
            ("settings", { SettingsScreen() }),
            ("toolchain", { ToolchainScreen() }),
            ("profiles", { ProfilesScreen() }),
            ("styles", { StyleListScreen() }),
            ("hide", { HideScreen(hidden: [], onChange: { _ in }) }),
            ("library", { LibraryScreen() }),
            ("new map", { RecipeScreen(region: region, settings: ctx.settings, hasSeamPatch: true) }),
            (
                "profile",
                {
                    ProfileEditScreen(
                        profile: BuildProfile(id: "test", name: "Profile", choices: BuildChoices()),
                        settings: ctx.settings,
                        hasSeamPatch: true
                    )
                }
            ),
            ("zoom plan", { ZoomPlanEditScreen(plan: ZoomPlan.builtins[0], settings: ctx.settings) }),
            ("style", { StyleDetailScreen(style: style) }),
            ("points", { TypeBrowserScreen(document: StyleDocument.load(style), kind: .point) }),
            ("polygons", { TypeBrowserScreen(document: StyleDocument.load(style), kind: .polygon) }),
            ("draw order", { DrawOrderScreen(document: StyleDocument.load(style)) })
        ]
    }

    /// A tool of each state, so the rows are drawn rather than the probe's wait.
    private func fakeTools() {
        let states: [ToolStatus.State] = [.ready, .missing, .broken, .ready]
        ctx.useForTesting(
            tools: states.enumerated().map { at, state in
                var tool = ToolStatus(
                    id: "tool-\(at)",
                    name: "tool \(at)",
                    detail: "used for this",
                    state: state,
                    installable: true,
                    isOptional: at == 3
                )
                tool.path = state == .ready ? "/usr/local/bin/tool" : nil
                tool.version = state == .ready ? "1.0" : nil
                return tool
            }
        )
    }

    func testNoFaintTextSitsOnTheSelectionBar() async {
        let theme = ctx.theme
        let lifted = [theme.selectionBg, theme.raisedBg, theme.headerBg]
        fakeTools()
        let was = L10n.current
        defer { L10n.use(was) }
        var complaints: [String] = []
        for language in [Lang.en, .ru] {
            L10n.use(language)
            for (width, height) in [(110, 40), (80, 24)] {
                for (name, make) in screens {
                    let screen = make()
                    for row in 0..<Self.rows {
                        let surface = Surface()
                        surface.resize(width, height)
                        surface.clear(theme.base)
                        screen.tick(ctx)
                        let rect = Rect(x: 2, y: 2, w: width - 4, h: height - 4)
                        screen.render(into: surface, rect: rect, ctx: ctx)
                        screen.renderOverlay(into: surface, rect: rect, ctx: ctx)
                        for y in 0..<surface.height {
                            let line = (0..<surface.width).compactMap { surface.cell($0, y) }
                            let faint = line.filter { cell in
                                cell.ch != " " && lifted.contains(cell.style.bg)
                                    && (cell.style.fg == theme.faint || cell.style.fg == theme.rule)
                            }
                            if !faint.isEmpty {
                                complaints.append(
                                    "\(name) \(language) \(width)x\(height), cursor on row \(row): \(String(faint.map(\.ch)))"
                                )
                            }
                        }
                        _ = screen.handle(.down, ctx: ctx)
                    }
                }
            }
        }
        XCTAssertTrue(complaints.isEmpty, complaints.joined(separator: "\n"))
    }
}

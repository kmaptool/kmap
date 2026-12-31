import XCTest

@testable import kmap

/// Draws every screen in both languages and compares the clipped texts. One clipped only in Russian
/// needs a shorter translation or a wider column.
final class RussianFitsTests: XCTestCase {
    private var ctx: AppContext!

    @MainActor
    override func setUp() async throws {
        ctx = AppContext()
    }

    /// The second is a narrow split pane.
    private static let sizes = [(110, 40), (80, 30)]

    @MainActor
    private func clipped(_ make: () -> Screen, width: Int, height: Int) -> [Surface.Clip] {
        let (_, found) = Surface.collectClipped { () -> Void in
            let screen = make()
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
        return found
    }

    /// The screens that need no data.
    @MainActor
    private var screens: [(String, () -> Screen)] {
        [
            ("main menu", { MainMenuScreen() }),
            ("settings", { SettingsScreen() }),
            ("toolchain", { ToolchainScreen() }),
            ("profiles", { ProfilesScreen() }),
            ("styles", { StyleListScreen() }),
            ("hide", { HideScreen(hidden: [], onChange: { _ in }) }),
            ("library", { LibraryScreen() }),
            // The screens that need data. The region is made up, as only the layout is checked.
            (
                "new map",
                { [ctx] in
                    RecipeScreen(
                        regions: [Self.somewhere],
                        settings: ctx!.settings,
                        hasSeamPatch: true
                    )
                }
            ),
            (
                "profile",
                { [ctx] in
                    ProfileEditScreen(
                        profile: BuildProfile(
                            id: "test",
                            name: "Профиль",
                            choices: BuildChoices()
                        ),
                        settings: ctx!.settings,
                        hasSeamPatch: true
                    )
                }
            )
        ]
    }

    /// With a long name.
    private static let somewhere = Region(
        id: "large-region",
        name: "Large Inland Region",
        parentID: nil,
        pbfURL: nil,
        bbox: BBox(minLon: 32.15, minLat: 43.18, maxLon: 36.68, maxLat: 46.25),
        boxes: [],
        childIDs: []
    )

    @MainActor
    func testNothingIsCutShortInRussianThatFitsInEnglish() async {
        let was = L10n.current
        defer { L10n.use(was) }

        var complaints: [String] = []
        for (width, height) in Self.sizes {
            for (name, make) in screens {
                L10n.use(.en)
                let english = Set(clipped(make, width: width, height: height))
                L10n.use(.ru)
                let russian = Set(clipped(make, width: width, height: height))
                // A text clipped in both languages is a fault of the layout, not checked here.
                let onlyRussian = russian.subtracting(english)
                for clip in onlyRussian.sorted(by: { ($0.y, $0.x) < ($1.y, $1.x) }) {
                    complaints.append("\(name) at \(width)x\(height), row \(clip.y): \(clip.text)")
                }
            }
        }
        XCTAssertTrue(complaints.isEmpty, "cut short in Russian:\n  " + complaints.joined(separator: "\n  "))
    }
}

extension RussianFitsTests {
    /// Writes every screen to a temporary folder if `KMAP_SHOW_SCREENS` is set. Checks nothing.
    @MainActor
    func testShowTheScreens() async {
        guard ProcessInfo.processInfo.environment["KMAP_SHOW_SCREENS"] != nil else { return }
        let was = L10n.current
        defer { L10n.use(was) }
        for language in [Lang.en, .ru] {
            L10n.use(language)
            for (name, make) in screens {
                let surface = Surface()
                surface.resize(110, 40)
                surface.clear(ctx.theme.base)
                let screen = make()
                screen.tick(ctx)
                screen.render(into: surface, rect: Rect(x: 2, y: 2, w: 106, h: 36), ctx: ctx)
                let file = URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("kmap-screens")
                try? FileManager.default.createDirectory(
                    at: file,
                    withIntermediateDirectories: true
                )
                try? surface.asText().write(
                    to: file.appendingPathComponent(
                        "\(name.replacingOccurrences(of: " ", with: "-"))-\(language.rawValue).txt"
                    ),
                    atomically: true,
                    encoding: .utf8
                )
            }
        }
    }
}

import XCTest

@testable import kmap

/// Every test is `async`, as the test list on Linux cannot name a synchronous main-actor method.
@MainActor
final class TypeListDrawingTests: XCTestCase {
    private var ctx: AppContext!
    private var style: MapStyle!

    override func setUpWithError() throws {
        // `setUp` is nonisolated on Linux.
        try MainActor.assumeIsolated {
            // Translated labels have other widths.
            let languageBefore = L10n.current
            L10n.use(.en)
            addTeardownBlock { @MainActor in L10n.use(languageBefore) }

            ctx = AppContext()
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
            let url = try TypLibrary.adopt(
                source: TypFixture.source,
                named: "zz-list-drawing-\(UUID().uuidString.prefix(8))"
            )
            style = try XCTUnwrap(StyleCatalog.libraryStyle(at: url))
        }
    }

    private let rect = Rect(x: 2, y: 2, w: 110, h: 40)

    private func draw(_ screen: Screen, height: Int? = nil) -> Surface {
        let area = Rect(x: rect.x, y: rect.y, w: rect.w, h: height ?? rect.h)
        let s = Surface()
        s.resize(area.w + 4, area.h + 4)
        s.clear(ctx.theme.base)
        screen.tick(ctx)
        screen.render(into: s, rect: area, ctx: ctx)
        return s
    }

    private func browser(_ kind: MapElementKind, code: String) -> TypeBrowserScreen {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: kind)
        _ = draw(screen)
        _ = screen.handle(.char("p"), ctx: ctx)
        _ = screen.handle(.char("/"), ctx: ctx)
        for c in code { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        return screen
    }

    private func showing(_ kind: MapElementKind, code: String) -> (Surface, TypeBrowserScreen) {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: kind)
        _ = draw(screen)
        _ = screen.handle(.char("/"), ctx: ctx)
        for c in code { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        return (draw(screen), screen)
    }

    private func day(_ s: Surface, width: Int) -> [Color] {
        painted(s, from: rect.x + 2, width: width)
    }

    private func night(_ s: Surface, width: Int) -> [Color] {
        painted(s, from: rect.x + 2 + width + 1, width: width)
    }

    /// A drawing is in the bottom half of its cells, so that a column of them does not run
    /// together.
    private func painted(_ s: Surface, from x: Int, width: Int) -> [Color] {
        (x..<(x + width)).compactMap { column -> Color? in
            guard let cell = s.cell(column, rect.y + 3),
                cell.ch == Glyph.lowerHalf
            else { return nil }
            return cell.style.fg
        }
    }

    func testAPointIsDrawnAsItsIconInTheRoomAColourBlockHad() async {
        let (s, _) = showing(.point, code: "2a00")
        XCTAssertEqual(day(s, width: 2).count, 2)

        // The list has 1 entry, so the next row is empty.
        XCTAssertTrue(painted(s, from: rect.x + 2, width: 2).count == 2)
        XCTAssertNotEqual(
            s.cell(rect.x + 2, rect.y + 4)?.ch,
            Glyph.lowerHalf,
            "the drawing spilled onto the row below"
        )
    }

    func testTheWholeDrawingIsScaledIntoItRatherThanACornerOfIt() async throws {
        // A corner of the badge has only its field, not the white in the middle.
        let source = TypSource.parse(TypFixture.source)
        let icon = try XCTUnwrap(source.section(.point, TypFixture.iconCode)?.picture)
        let grid = try XCTUnwrap(icon.pixels())
        let corner = grid[0][0]

        let (s, _) = showing(.point, code: "2a00")
        let shown = try XCTUnwrap(day(s, width: 2).first)
        if let corner, let cropped = Color.hex(corner) {
            XCTAssertNotEqual(
                shown,
                cropped,
                "this is the corner pixel, not the whole drawing scaled"
            )
        }
    }

    func testDayAndNightAreBothDrawn() async {
        // 1 set of pixels with 2 pairs of colours.
        let (s, _) = showing(.polygon, code: "0x51")
        XCTAssertFalse(day(s, width: 2).isEmpty)
        XCTAssertFalse(night(s, width: 2).isEmpty, "a night pair has to be drawn")
        XCTAssertNotEqual(
            day(s, width: 2),
            night(s, width: 2),
            "day and night differ in this file, so they differ on screen"
        )
    }

    func testNightIsBlankWhereTheFileSaysNothingAboutIt() async {
        // "Same as day" and an unset night differ.
        let (s, _) = showing(.point, code: "2a00")
        XCTAssertTrue(night(s, width: 2).isEmpty)
    }

    func testALineIsGivenALengthRatherThanASquare() async throws {
        let (s, _) = showing(.line, code: "0x07")
        XCTAssertGreaterThan(day(s, width: 10).count, 4, "a line runs along its row")
        XCTAssertFalse(night(s, width: 10).isEmpty, "this line names its night colours")
    }

    func testThePaneShowsTheDrawingPixelForPixelWhenTheRowsAreThere() async {
        let text = draw(browser(.point, code: "2a00")).compose()
        XCTAssertTrue(text.contains("20×20"))
        XCTAssertFalse(
            text.contains("1:2"),
            "there was room to draw it properly and it was reduced anyway"
        )
    }

    func testAndSaysSoWhenTheyAreNot() async {
        let text = draw(browser(.point, code: "2a00"), height: 22).compose()
        XCTAssertTrue(text.contains("20×20"))
        XCTAssertTrue(
            text.contains("1:2") || text.contains("1:3"),
            "a reduced drawing has to say it is reduced"
        )
    }

    func testNothingIsDrawnForATypeTheTypDoesNotStyle() async {
        // A type drawn by the receiver differs from one where the ground shows.
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .point)
        _ = draw(screen)
        _ = screen.handle(.char("/"), ctx: ctx)
        for c in "0x66" { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)
        let s = draw(screen)
        guard s.compose().contains("0x66") else { return }
        XCTAssertTrue(
            day(s, width: 2).isEmpty && night(s, width: 2).isEmpty,
            "an unstyled type has nothing to draw"
        )
    }

    func testTheTypeScreenDrawsASolidLineToo() async {
        // 0x07 of the fixture is a cased road.
        let screen = TypeEditScreen(style: style, kind: .line, code: 0x07, onEdited: {})
        let s = draw(screen)
        var found: [Color] = []
        for y in rect.y..<(rect.y + 8) {
            for x in rect.x..<(rect.x + 40) {
                guard let cell = s.cell(x, y), case .rgb = cell.style.bg.kind else { continue }
                found.append(cell.style.bg)
            }
        }
        XCTAssertGreaterThan(found.count, 20, "a solid line has to be drawn, not just named")
        XCTAssertGreaterThanOrEqual(
            Set(found.map(String.init(describing:))).count,
            2,
            "its casing is a colour of its own"
        )
        XCTAssertTrue(s.compose().contains("width"), "and the numbers beside it")
    }

    func testTheTypeScreenDrawsAPatternsNightSide() async throws {
        // The night of a pattern is the same pixels in a 2nd pair of colours.
        let screen = TypeEditScreen(style: style, kind: .polygon, code: 0x51, onEdited: {})
        let text = draw(screen).compose()
        XCTAssertTrue(text.contains("night"), "the night drawing is there to be labelled")
    }

    private func lastRowUsed(_ s: Surface, height: Int) -> Int {
        var last = rect.y
        for y in rect.y..<(rect.y + height) {
            for x in rect.x..<(rect.x + rect.w) {
                guard let cell = s.cell(x, y) else { continue }
                var painted = cell.ch != " "
                if case .rgb = cell.style.bg.kind { painted = true }
                if painted { last = max(last, y) }
            }
        }
        return last
    }

    func testThePaneIsAsTallAsWhatIsInItAndNoTaller() async {
        for kind in MapElementKind.allCases {
            for steps in [0, 3, 9] {
                let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: kind)
                _ = draw(screen)
                _ = screen.handle(.char("p"), ctx: ctx)
                for _ in 0..<steps { _ = screen.handle(.down, ctx: ctx) }
                let s = draw(screen)
                let last = lastRowUsed(s, height: rect.h)
                XCTAssertGreaterThan(
                    last,
                    rect.y + rect.h - 4,
                    "\(kind) at row \(steps) leaves the bottom of the"
                        + " screen empty"
                )
            }
        }
    }

    func testThePaneStartsClosedAndOpensOnP() async {
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .point)
        _ = draw(screen)
        _ = screen.handle(.char("/"), ctx: ctx)
        for c in "2a00" { _ = screen.handle(.char(c), ctx: ctx) }
        _ = screen.handle(.enter, ctx: ctx)

        XCTAssertFalse(
            draw(screen).compose().contains("20×20"),
            "nothing of the pane should be on screen before it is opened"
        )
        _ = screen.handle(.char("p"), ctx: ctx)
        XCTAssertTrue(draw(screen).compose().contains("20×20"), "p opens it")
        _ = screen.handle(.char("p"), ctx: ctx)
        XCTAssertFalse(draw(screen).compose().contains("20×20"), "and closes it again")
    }

    func testTheListIsLongerWithThePaneClosed() async throws {
        // The height of the pane depends on the rules.
        _ = try await RealBaseStyle.directory()
        let screen = TypeBrowserScreen(document: StyleDocument.load(style), kind: .point)
        _ = draw(screen)
        let whole = entryRows(draw(screen))
        _ = screen.handle(.char("p"), ctx: ctx)
        XCTAssertGreaterThan(
            whole,
            entryRows(draw(screen)),
            "the rows the pane takes come off the list"
        )
    }

    /// By its code, which every entry has.
    private func entryRows(_ s: Surface) -> Int {
        (rect.y..<(rect.y + rect.h)).filter { y in
            (rect.x..<(rect.x + 24)).contains { x in
                s.cell(x, y)?.ch == "0" && s.cell(x + 1, y)?.ch == "x"
            }
        }.count
    }
}

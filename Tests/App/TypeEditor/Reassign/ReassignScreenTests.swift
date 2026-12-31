import XCTest

@testable import kmap

@MainActor
final class ReassignScreenTests: ScreenTestCase {
    func testEscBackToTheRulesClearsTheRefusal() async {
        let screen = screen()
        press(.tab, .char("z"), .char("z"), .enter, on: screen)
        XCTAssertTrue(screen.notice.isError)
        XCTAssertEqual(screen.typed.text, "zz", "it stays to be corrected")

        press(.esc, on: screen)
        XCTAssertEqual(screen.stage, .target, "the first Esc only stops the typing")
        XCTAssertFalse(screen.isTyping)
        press(.esc, on: screen)
        XCTAssertEqual(screen.stage, .rule)
        XCTAssertNil(screen.notice.text)
    }

    func testACodeIsPasted() async {
        let screen = screen()
        press(.tab, .paste("0x2f"), on: screen)
        XCTAssertEqual(screen.typed.text, "0x2f")
    }

    func testARefusalIsDrawnWhereNothingMatches() async {
        let screen = screen()
        type("no such row", into: screen)
        press(.tab, .char("z"), .enter, on: screen)
        XCTAssertTrue(screen.targets.isEmpty)
        XCTAssertTrue(drawn(screen).contains(screen.notice.text ?? "@@"))
    }

    /// A rule written twice would move in both places.
    func testEscBackToTheFeaturesClearsTheRefusal() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("rules-\(UUID().uuidString)")
        addTeardownBlock { FileTools.removeIfPresent(folder) }
        Folders.ensure(folder)
        let rule = "landuse=quarry [0x16 resolution 22]\n"
        for file in MapElementKind.allCases.map(\.ruleFile) {
            try FileTools.write(rule + rule, to: folder.appendingPathComponent(file))
        }
        let style = MapStyle(
            id: "quarries",
            name: "Quarries",
            summary: "",
            origin: .builtin,
            styleDirectory: folder,
            typURL: nil,
            familyID: 6324,
            productID: 1
        )
        let document = StyleDocument.load(style)
        let screen = ReassignScreen(document: document, kind: .polygon, bindingTo: 0x17, onReassigned: {})
        press(.enter, .enter, on: screen)
        XCTAssertEqual(screen.stage, .rule)
        XCTAssertTrue(screen.notice.isError)
        press(.esc, on: screen)
        XCTAssertEqual(screen.stage, .source)
        XCTAssertNil(screen.notice.text)
    }

    private func screen() -> ReassignScreen {
        let screen = ReassignScreen(
            document: StyleDocument.load(RecipeFormFixture.plain),
            kind: .polygon,
            code: 0x16,
            onReassigned: {}
        )
        screen.stage = .target
        return screen
    }
}

import XCTest

@testable import kmap

@MainActor
final class MainMenuStatusPanelTests: XCTestCase {
    /// The settings are then the defaults.
    func testADamagedSettingsFileIsNamed() async throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file)
        Paths.bootstrap()
        try FileTools.write("not json", to: file)
        let damaged = AppContext()
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.root.appendingPathComponent("settings.unreadable.json"))
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        XCTAssertTrue(drawn(damaged).contains("settings.json"))
        damaged.settings.update { $0.javaHeapGB = 7 }
        XCTAssertTrue(drawn(damaged).contains("settings.unreadable.json"), "where the copy is")
        let next = drawn(AppContext())
        XCTAssertFalse(next.contains("settings.json") || next.contains("settings.unreadable"))
    }

    /// The load goes on for a newer index, or for the outlines.
    func testTheRegionsInUseAreCountedBeforeTheLoadEnds() async throws {
        let listing = ["features": [["properties": ["id": "andorra", "name": "Andorra"]]]]
        let index = RegionIndex(), ctx = AppContext(index: index)
        XCTAssertEqual(ctx.regions.state, .idle)
        XCTAssertFalse(drawn(ctx).contains(t("%d available", 1)))
        try index.parse(try JSONSerialization.data(withJSONObject: listing))
        XCTAssertTrue(drawn(ctx).contains(t("%d available", 1)))
    }

    private func drawn(_ ctx: AppContext) -> String {
        let surface = Surface()
        surface.resize(80, 30)
        surface.clear(ctx.theme.base)
        MainMenuStatusPanel(selected: nil, ctx: ctx).draw(into: surface, rect: Rect(x: 2, y: 2, w: 60, h: 26))
        return surface.compose()
    }
}

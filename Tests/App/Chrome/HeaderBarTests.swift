import XCTest

@testable import kmap

final class HeaderBarTests: XCTestCase {
    /// A wide character counts as 2 cells.
    func testALongTitleLeavesRoomForTheClock() {
        let surface = Surface()
        for title in [String(repeating: "a", count: 90), String(repeating: "山", count: 45)] {
            surface.resize(60, 1)
            surface.clear(Theme().base)
            HeaderBar(surface: surface, theme: Theme()).draw(
                title: title,
                load: MachineLoad(cpu: nil, usedMemory: 0, totalMemory: 0),
                width: 60
            )
            let row = surface.asText()
            XCTAssertTrue(row.contains("… "), row)
            XCTAssertTrue(row.contains(Fmt.clock().suffix(3)), row)
        }
    }

    /// With a gap after the title.
    func testTheLoadIsShownWhereItFits() {
        let surface = Surface(), load = MachineLoad(cpu: 0.5, usedMemory: 0, totalMemory: 0), cpu = t("cpu %d%%", 50)
        let room = 60 - 4 - Fmt.clock().count - 2 - cpu.count - Text.cellWidth("  kmap   ")
        for (length, isShown) in [(room - 2, true), (room + 2, false)] {
            surface.resize(60, 1)
            surface.clear(Theme().base)
            let title = String(repeating: "a", count: length)
            HeaderBar(surface: surface, theme: Theme()).draw(title: title, load: load, width: 60)
            XCTAssertEqual(surface.asText().contains(cpu), isShown, surface.asText())
        }
    }
}

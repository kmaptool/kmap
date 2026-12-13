import XCTest

@testable import kmap

final class ZoomLaddersTests: XCTestCase {
    private func ladder(_ resolutions: Int...) -> [ZoomRung] {
        resolutions.enumerated().map { ZoomRung(level: $0.offset, resolution: $0.element) }
    }

    func testTilesOnOneLadderAreCountedTogether() {
        let ladders = ZoomLadders(byTile: ["a": ladder(24, 22), "b": ladder(24, 22)])
        XCTAssertEqual(
            ladders.lines,
            ["  zoom ladder ×2: L0→res 24, L1→res 22", "    2 tile(s), all on the same ladder · resolutions 22…24"]
        )
    }

    func testEquallyCommonLaddersKeepOneOrder() {
        let first = "  zoom ladder ×1: L0→res 16", second = "  zoom ladder ×1: L0→res 24"
        for n in 0..<20 {
            let ladders = ZoomLadders(byTile: ["x\(n)": ladder(24), "y\(n)": ladder(16)])
            XCTAssertEqual(ladders.lines, [first, second, "    2 tile(s), ladders differ · resolutions 16…24"])
        }
    }

    func testATileAloneIsComparedWithNothing() {
        XCTAssertEqual(ZoomLadders(byTile: ["a": ladder(24)]).lines, ["  zoom ladder ×1: L0→res 24"])
        XCTAssertEqual(ZoomLadders(byTile: [:]).lines, [])
    }

    func testATileThatCannotBeReadIsCounted() throws {
        let map = try ImgFixture.container([("1", "TRE", [0])], into: scratchFolder())
        let ladders = ZoomLadders(of: map, in: ImgContainer.directory(of: map))
        XCTAssertEqual(ladders.lines, ["  1 tile(s) could not be read"])
    }
}

import XCTest

@testable import kmap

final class SourceCellsTests: ReliefTestCase {
    func testASourceIsLeftWhatThoseBeforeItLack() throws {
        try plant("COP1", ["N44E034", "N44E035"])
        let build = context("copernicus1,fabdem1", log: Log(showing: .debug))
        let cells = SourceCells(context: build, relief: Relief(build))
        XCTAssertEqual(cells.left(to: CopernicusDEM.glo30).count, 4)
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
        XCTAssertEqual(cells.left(to: FABDEM.v12).map(\.lat), [45, 45])
        XCTAssertEqual(
            build.log.snapshot().map(\.text),
            ["2 cell(s) already covered by an earlier source — this one fills the 2 left"]
        )
    }
}

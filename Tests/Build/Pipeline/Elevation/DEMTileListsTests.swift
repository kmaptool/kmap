import XCTest

@testable import kmap

final class DEMTileListsTests: XCTestCase {
    /// In the Pacific, where no cache has a tile.
    private let wanted = [cell(-9, -140), cell(-9, -139), cell(-10, -140)]

    func testOnlyThePublishedCellsAreAskedFor() async {
        let list: Set = [cell(-9, -140), cell(-10, -140), cell(50, 50)]
        let share = await DEMTileLists { _ in list }.share(CopernicusDEM.glo30, of: wanted)
        XCTAssertEqual(share.missing, wanted)
        XCTAssertEqual(share.asked, [cell(-9, -140), cell(-10, -140)])
        XCTAssertEqual(share.unpublished.count, 1)
        XCTAssertTrue(share.listed)
    }

    func testWithoutAListEveryCellIsAskedFor() async {
        let share = await DEMTileLists { _ in nil }.share(CopernicusDEM.glo30, of: wanted)
        XCTAssertEqual(share.asked, wanted)
        XCTAssertEqual(share.unpublished, [])
        XCTAssertFalse(share.listed)
    }

    /// The next build of the session requests it again.
    func testAStoppedReadIsNoAnswer() async throws {
        let asked = Counter(), wanted = wanted
        let lists = DEMTileLists { _ in
            if asked.incremented() == 1 {
                withUnsafeCurrentTask { $0?.cancel() }
                return nil
            }
            return [wanted[0]]
        }
        _ = await Task { await lists.share(CopernicusDEM.glo30, of: wanted) }.value
        let share = await lists.share(CopernicusDEM.glo30, of: wanted)
        XCTAssertEqual(share.asked, [wanted[0]])
    }
}

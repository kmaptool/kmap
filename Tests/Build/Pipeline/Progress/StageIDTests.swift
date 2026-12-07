import XCTest

@testable import kmap

final class StageIDTests: XCTestCase {
    func testEveryStageHasSomethingToCallItself() {
        for id in StageID.allCases {
            XCTAssertFalse(id.title.isEmpty, id.rawValue)
        }
        XCTAssertEqual(StageID.allCases.count, 8)
        XCTAssertEqual(
            StageID.allCases.map(\.rawValue),
            [
                "preflight", "dataUpdate", "download", "elevation", "elevationBuild",
                "split", "compile", "collect"
            ]
        )
    }

    func testOnlyTheElevationPairRunsBeside() {
        let beside = StageID.allCases.filter(\.runsBeside)
        XCTAssertEqual(beside, [.elevation, .elevationBuild])
    }
}

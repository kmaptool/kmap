import XCTest

@testable import kmap

final class PBFErrorTests: XCTestCase {
    func testASizeJustOverTheLimitIsNotGivenAsTheLimit() {
        XCTAssertEqual(
            "\(PBFError.oversized(PBFSchema.maxUncompressedBlob + 1))",
            "the file is damaged: a blob size of 33 MB is over the format limit of 32 MB"
        )
    }

    func testTheErrorHasTheSameTextForAnAlert() {
        XCTAssertEqual(PBFError.empty.localizedDescription, "\(PBFError.empty)")
    }

    func testAnUnsupportedFeatureIsExplainedWhereItIsKnown() {
        XCTAssertEqual(
            ["HistoricalInformation", "Sort.Type_then_ID"].map { "\(PBFError.unsupportedFeature($0))" },
            [
                "the required feature HistoricalInformation is not supported (a history file)",
                "the required feature Sort.Type_then_ID is not supported"
            ]
        )
    }
}
